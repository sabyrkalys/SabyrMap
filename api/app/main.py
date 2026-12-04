from fastapi import FastAPI
from fastapi.staticfiles import StaticFiles

from app.routers.auth import router as auth_router
from app.routers.apex_sso import router as apex_sso_router
from app.routers.maps import router as maps_router
from app.routers.preview import router as preview_router, ASSETS as preview_assets
from app.routers.regions import router as regions_router
from app.routers.shares import router as shares_router
from app.routers.tracks import router as tracks_router
from app.routers.waypoints import router as waypoints_router

app = FastAPI(title="SabyrMap SaaS API")
app.include_router(auth_router)
app.include_router(apex_sso_router)
app.include_router(waypoints_router)
app.include_router(tracks_router)
app.include_router(shares_router)
app.include_router(maps_router)
app.include_router(preview_router)
app.mount("/preview/assets", StaticFiles(directory=preview_assets), name="preview-assets")
app.include_router(regions_router)


@app.get("/health")
def health():
    return {"status": "ok"}
