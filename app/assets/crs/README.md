# Offline coordinate-system catalog

Definitions are generated independently from PROJ/EPSG with `tools/build/generate_crs_catalog.py`, using pyproj 3.7.2, PROJ 9.5.1, EPSG 11.022 and Babel 2.19.0. No third-party application code or coordinate definitions are copied. Source country metadata comes from CLDR/Babel. See PROJ-LICENSE.txt and https://proj.org/about.html .

The picker follows the 82 country/region headings, geographic labels and order observed in the reference UI on 2026-12-03, plus WORLD, UTM ZONES and POLAR. `tools/build/reference_crs_sections.json` records those headings; `apply_crs_picker_groups.py` maps them to the independently generated definitions. All 5730 bundled CRS remain accessible to explicit offline identifier import, including definitions outside the visible groups. The definitions and contents within each group are from PROJ/EPSG and may differ from the reference application's catalog.

4893 transformations passed two independent PROJ reference points with an error below 2 m in proj4dart 3.0.0. Remaining records have an explicit unavailable status; missing datum operations/grids and unsupported algorithms are never replaced with an identity transform. Reported datum accuracy may be lower than the numerical comparison tolerance.

To reproduce, run the pinned uv command in `generate_crs_catalog.py`, then `verify_crs_catalog.dart` against the generated samples. Finally run:

```
uv run --with pyproj==3.7.2 python tools/build/apply_crs_picker_groups.py \
  validated_catalog.json tools/build/reference_crs_sections.json app/assets/crs/catalog.json
```

The verification report is in `catalog.json.validation`; independent reference samples are in `app/test/map/tools/fixtures/crs_proj_reference.json`. PROJ transformer network grid download is disabled during generation.

CRS documentation: https://proj.org/en/stable/resource_files.html and https://proj.org/en/stable/apps/projinfo.html . Public identifier lookup only when explicitly importing an unknown EPSG/ESRI/SR-ORG uses https://spatialreference.org/ . Raw PROJ/WKT and bundled identifiers work offline.
