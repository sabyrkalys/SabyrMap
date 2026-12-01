"""Apex SSO gateway. Credentials and TLS trust are configured on the server."""
import base64
import binascii
import re
from pathlib import Path

import httpx
from fastapi import APIRouter, HTTPException
from pydantic import BaseModel, Field

from app.config import settings

router = APIRouter(prefix="/sso/apex", tags=["apex-sso"])
_PKCE = re.compile(r"^[A-Za-z0-9_-]{43}$")
_VERIFIER = re.compile(r"^[A-Za-z0-9._~-]{43,128}$")


class BeginRequest(BaseModel):
    codeChallenge: str


class ExchangeRequest(BaseModel):
    authorizationId: str = Field(min_length=1, max_length=256)
    codeVerifier: str


class TokenRequest(BaseModel):
    accessToken: str = Field(min_length=1, max_length=8192)


def _configuration():
    url = settings.APEX_SSO_URL.rstrip("/")
    if not url.startswith("https://") or not all((settings.APEX_SSO_CLIENT_ID, settings.APEX_SSO_KEY_FILE, settings.APEX_SSO_CA_FILE)):
        raise HTTPException(503, "Apex SSO не настроен")
    try:
        key = Path(settings.APEX_SSO_KEY_FILE).read_text(encoding="utf-8").strip()
        if len(base64.b64decode(key, validate=True)) != 32:
            raise ValueError("key length")
        if not Path(settings.APEX_SSO_CA_FILE).is_file():
            raise ValueError("missing certificate")
    except (OSError, ValueError, binascii.Error):
        raise HTTPException(503, "Apex SSO не настроен") from None
    return url, settings.APEX_SSO_CLIENT_ID, key, settings.APEX_SSO_CA_FILE


async def _call(operation: str, payload: dict):
    url, client_id, key, certificate = _configuration()
    body = {"clientId": client_id, **payload}
    if operation == "begin":
        body["clientKey"] = key
    try:
        async with httpx.AsyncClient(verify=certificate, timeout=10, follow_redirects=False, trust_env=False) as client:
            extensions = {"sni_hostname": settings.APEX_SSO_TLS_NAME} if settings.APEX_SSO_TLS_NAME else None
            response = await client.post(f"{url}/sso/{operation}", json=body, extensions=extensions)
            response.raise_for_status()
            data = response.json()
    except (httpx.HTTPError, ValueError):
        raise HTTPException(502, "Не удалось связаться с Apex") from None
    if not isinstance(data, dict) or data.get("success") is not True or not isinstance(data.get("data"), dict):
        raise HTTPException(502, "Ошибка ответа Apex")
    return data["data"]


@router.post("/begin")
async def begin(payload: BeginRequest):
    if not _PKCE.fullmatch(payload.codeChallenge):
        raise HTTPException(400, "Неверный PKCE challenge")
    return await _call("begin", {"codeChallenge": payload.codeChallenge})


@router.post("/exchange")
async def exchange(payload: ExchangeRequest):
    if not _VERIFIER.fullmatch(payload.codeVerifier):
        raise HTTPException(400, "Неверный PKCE verifier")
    return await _call("exchange", payload.model_dump())


@router.post("/validate")
async def validate(payload: TokenRequest):
    return await _call("validate", payload.model_dump())


@router.post("/revoke")
async def revoke(payload: TokenRequest):
    return await _call("revoke", payload.model_dump())
