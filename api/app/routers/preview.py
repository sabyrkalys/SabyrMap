"""Self-hosted location preview; point coordinates stay in the URL fragment."""

import copy
import json
from pathlib import Path
from urllib.parse import urlsplit

from fastapi import APIRouter, HTTPException
from fastapi.responses import FileResponse, JSONResponse, RedirectResponse

from app.config import settings

router = APIRouter(prefix="/preview", tags=["preview"])
ASSETS = Path(__file__).resolve().parents[1] / "static" / "preview"


def _tiles_base() -> str:
    base = settings.PREVIEW_TILES_BASE_URL.rstrip("/")
    parts = urlsplit(base)
    if parts.query or parts.fragment or any(c.isspace() for c in base):
        raise ValueError("Invalid preview tile gateway")
    if parts.scheme:
        if parts.scheme not in {"http", "https"} or not parts.hostname or parts.username or parts.password:
            raise ValueError("Invalid preview tile gateway")
    elif not base.startswith("/") or base.startswith("//"):
        raise ValueError("Invalid preview tile gateway")
    return base


def preview_style() -> dict:
    root = Path(settings.TILES_PATH).resolve()
    path = (root / settings.PREVIEW_STYLE_PATH).resolve()
    if not path.is_relative_to(root):
        raise ValueError("Preview style must be inside the tile storage")
    style = json.loads(path.read_text(encoding="utf-8"))
    if not isinstance(style, dict) or style.get("version") != 8 or not isinstance(style.get("sources"), dict):
        raise ValueError("Invalid preview style")
    style = copy.deepcopy(style)
    base = _tiles_base()

    def resource(url: str) -> str:
        # Published styles may contain development hosts. Never request those
        # hosts from the browser: use this deployment's own tile gateway.
        parts = urlsplit(url)
        path = parts.path
        if path.startswith("/tiles/"):
            path = path[len("/tiles"):]
        return base + "/" + path.lstrip("/")

    for source in style["sources"].values():
        if not isinstance(source, dict):
            raise ValueError("Invalid preview source")
        if "tiles" in source:
            source["tiles"] = [resource(url) for url in source["tiles"]]
        for key in ("url", "data"):
            if isinstance(source.get(key), str):
                source[key] = resource(source[key])
    if isinstance(style.get("glyphs"), str):
        style["glyphs"] = resource(style["glyphs"])
    if isinstance(style.get("sprite"), str):
        style["sprite"] = resource(style["sprite"])
    elif isinstance(style.get("sprite"), list):
        for sprite in style["sprite"]:
            sprite["url"] = resource(sprite["url"])
    return style


def _page_headers() -> dict[str, str]:
    parts = urlsplit(_tiles_base())
    tile_origin = f"{parts.scheme}://{parts.netloc}" if parts.scheme else ""
    return {
        "Cache-Control": "no-store",
        "Referrer-Policy": "no-referrer",
        "Content-Security-Policy": (
            "default-src 'self'; script-src 'self'; style-src 'self' 'unsafe-inline'; "
            f"connect-src 'self' {tile_origin}; img-src 'self' data: blob: {tile_origin}; "
            "worker-src 'self' blob:; object-src 'none'; base-uri 'self'; frame-ancestors 'self'"
        ),
    }


@router.get("", include_in_schema=False)
def preview_redirect():
    # A relative redirect also preserves an nginx /api prefix.
    return RedirectResponse("preview/", status_code=307)


@router.get("/", include_in_schema=False)
def preview_page():
    try:
        headers = _page_headers()
    except ValueError:
        raise HTTPException(503, "Preview is not configured") from None
    return FileResponse(ASSETS / "index.html", media_type="text/html", headers=headers)


@router.get("/style.json", include_in_schema=False)
def preview_map_style():
    try:
        return JSONResponse(preview_style(), headers={"Cache-Control": "no-store"})
    except (OSError, ValueError, TypeError, KeyError):
        raise HTTPException(503, "Preview map is not available") from None
