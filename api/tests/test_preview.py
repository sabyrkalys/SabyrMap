import json
from urllib.parse import urljoin

import pytest
from fastapi.testclient import TestClient

from app.config import settings
from app.main import app


@pytest.fixture()
def preview_client(tmp_path, monkeypatch):
    monkeypatch.setattr(settings, "TILES_PATH", str(tmp_path))
    monkeypatch.setattr(settings, "PREVIEW_STYLE_PATH", "v1/styles/vector-day.json")
    monkeypatch.setattr(settings, "PREVIEW_TILES_BASE_URL", "/tiles")
    path = tmp_path / "v1/styles/vector-day.json"
    path.parent.mkdir(parents=True)
    path.write_text(json.dumps({
        "version": 8,
        "sources": {
            "osm": {"type": "vector", "tiles": ["http://localhost:3000/osm/{z}/{x}/{y}"]},
            "overview": {"type": "raster", "tiles": ["https://old-host/tiles/overview/{z}/{x}/{y}"]},
        },
        "glyphs": "http://localhost:3000/font/{fontstack}/{range}",
        "sprite": "http://localhost:3000/sprite/sabyr",
        "layers": [],
    }))
    with TestClient(app) as client:
        yield client


def test_preview_is_public_and_assets_are_self_hosted(preview_client):
    response = preview_client.get("/preview/")
    assert response.status_code == 200
    assert "SabyrMap" in response.text
    assert "geo.ldks.net" not in response.text
    assert 'src="assets/preview.mjs"' in response.text
    assert response.headers["referrer-policy"] == "no-referrer"
    assert "script-src 'self'" in response.headers["content-security-policy"]
    for path in ["preview.mjs", "preview.css", "point.mjs", "vendor/maplibre-gl.mjs",
                 "vendor/maplibre-gl-worker.mjs", "vendor/maplibre-gl-shared.mjs", "vendor/maplibre-gl.css"]:
        result = preview_client.get("/preview/assets/" + path)
        assert result.status_code == 200
        if path.endswith(".mjs"):
            assert "javascript" in result.headers["content-type"]


def test_relative_redirect_and_resources_keep_reverse_proxy_prefix(preview_client):
    response = preview_client.get("/preview", follow_redirects=False)
    assert response.status_code == 307
    assert urljoin("https://maps.example.test/api/preview", response.headers["location"]) == \
        "https://maps.example.test/api/preview/"
    assert urljoin("https://maps.example.test/api/preview/", "assets/preview.mjs") == \
        "https://maps.example.test/api/preview/assets/preview.mjs"


def test_preview_style_rewrites_development_hosts_to_own_gateway(preview_client):
    response = preview_client.get("/preview/style.json")
    assert response.status_code == 200
    style = response.json()
    assert style["sources"]["osm"]["tiles"] == ["/tiles/osm/{z}/{x}/{y}"]
    assert style["sources"]["overview"]["tiles"] == ["/tiles/overview/{z}/{x}/{y}"]
    assert style["glyphs"] == "/tiles/font/{fontstack}/{range}"
    assert style["sprite"] == "/tiles/sprite/sabyr"
    assert "localhost" not in response.text and "old-host" not in response.text


def test_separate_own_tile_origin_is_used_in_style_and_page_policy(preview_client, monkeypatch):
    monkeypatch.setattr(settings, "PREVIEW_TILES_BASE_URL", "http://127.0.0.1:3001")
    style = preview_client.get("/preview/style.json").json()
    assert style["glyphs"].startswith("http://127.0.0.1:3001/")
    assert "http://127.0.0.1:3001" in preview_client.get("/preview/").headers["content-security-policy"]


@pytest.mark.parametrize("value", ["javascript:alert(1)", "//third-party.test/tiles", "https://host.test/tiles?token=x"])
def test_invalid_tile_gateway_does_not_get_embedded(preview_client, monkeypatch, value):
    monkeypatch.setattr(settings, "PREVIEW_TILES_BASE_URL", value)
    assert preview_client.get("/preview/").status_code == 503
    assert preview_client.get("/preview/style.json").status_code == 503


def test_missing_style_has_no_external_fallback(preview_client, monkeypatch):
    monkeypatch.setattr(settings, "PREVIEW_STYLE_PATH", "v1/styles/missing.json")
    response = preview_client.get("/preview/style.json")
    assert response.status_code == 503
    assert "http" not in response.text


def test_style_path_cannot_escape_storage(preview_client, monkeypatch):
    monkeypatch.setattr(settings, "PREVIEW_STYLE_PATH", "../private.json")
    assert preview_client.get("/preview/style.json").status_code == 503
