import asyncio
import base64

import httpx
import pytest
from fastapi import HTTPException

from app.routers import apex_sso


def configure(tmp_path, monkeypatch):
    key_file = tmp_path / "key"
    key_file.write_text(base64.b64encode(bytes(range(32))).decode())
    cert_file = tmp_path / "ca.pem"
    cert_file.write_text("test certificate")
    monkeypatch.setattr(apex_sso.settings, "APEX_SSO_URL", "https://apex:15002")
    monkeypatch.setattr(apex_sso.settings, "APEX_SSO_CLIENT_ID", "example-client")
    monkeypatch.setattr(apex_sso.settings, "APEX_SSO_KEY_FILE", str(key_file))
    monkeypatch.setattr(apex_sso.settings, "APEX_SSO_CA_FILE", str(cert_file))
    return key_file, cert_file


def test_gateway_sends_key_only_for_begin(tmp_path, monkeypatch):
    key_file, certificate = configure(tmp_path, monkeypatch)
    requests = []
    real_client = httpx.AsyncClient

    def fake_client(**options):
        assert options["verify"] == str(certificate)

        def handler(request):
            requests.append(request)
            return httpx.Response(200, json={"success": True, "data": {"status": "pending"}})

        return real_client(transport=httpx.MockTransport(handler))

    monkeypatch.setattr(apex_sso.httpx, "AsyncClient", fake_client)
    assert asyncio.run(apex_sso.begin(apex_sso.BeginRequest(codeChallenge="A" * 43))) == {"status": "pending"}
    asyncio.run(apex_sso.exchange(apex_sso.ExchangeRequest(authorizationId="test", codeVerifier="B" * 43)))
    import json

    begin, exchange = [json.loads(request.content) for request in requests]
    assert begin["clientKey"] == key_file.read_text()
    assert begin["clientId"] == "example-client"
    assert "clientKey" not in exchange
    assert exchange["codeVerifier"] == "B" * 43


def test_rejects_bad_key_and_pkce(tmp_path, monkeypatch):
    key_file, _ = configure(tmp_path, monkeypatch)
    key_file.write_text("invalid key")
    with pytest.raises(HTTPException) as error:
        asyncio.run(apex_sso.begin(apex_sso.BeginRequest(codeChallenge="A" * 43)))
    assert error.value.status_code == 503
    with pytest.raises(HTTPException) as error:
        asyncio.run(apex_sso.begin(apex_sso.BeginRequest(codeChallenge="short")))
    assert error.value.status_code == 400
