#!/usr/bin/env python3
"""Match observed menu labels/order without copying coordinate definitions.

Input: validated PROJ catalog and the public geographic names observed in the
reference UI. All CRS definitions remain the independently generated PROJ data.
"""
import argparse
import json
from pathlib import Path
import re
from pyproj.database import query_crs_info

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('catalog', type=Path)
parser.add_argument('labels', type=Path)
parser.add_argument('output', type=Path)
args = parser.parse_args()
data = json.loads(args.catalog.read_text())
labels = json.loads(args.labels.read_text())
aliases = {'BOSNIA AND HERZE.': 'BA', 'CAPE VERDE': 'CV', 'ESWATINI (SWAZILAND)': 'SZ',
           'KOREA': 'KR', 'MACEDONIA': 'MK', 'MYANMAR': 'MM', 'PALESTINE': 'PS', 'TURKEY': 'TR',
           'TRINIDAD AND TOBAGO': 'TT', 'EUROPA': 'europe', 'PARAGUAY': 'PY', 'SYRIA': 'SY'}
normalize = lambda text: text.upper().replace('&', 'AND').split(' (')[0].strip()
by_name = {normalize(row['name']): row['id'] for row in data['groups']}
visible = []
for label in labels:
    if label in {'WORLD', 'UTM ZONES', 'POLAR'}:
        continue
    name = label.split('·')[0].strip()
    code = aliases.get(name) or by_name.get(normalize(name))
    if code is None:
        raise ValueError(f'Unmapped reference label: {label}')
    visible.append({'id': code, 'label': label})
areas = {f'{info.auth_name}:{info.code}': info.area_of_use.name
         for info in query_crs_info(auth_name='EPSG', pj_types=['PROJECTED_CRS', 'GEOGRAPHIC_2D_CRS'], allow_deprecated=True)
         if info.area_of_use is not None}
for entry in data['entries']:
    # The source classifier prefers the leading country. Restore the two
    # reference sections whose EPSG areas name multiple countries.
    area = areas.get(entry['id'], '')
    for code, pattern in [('PY', r'\bParaguay\b'), ('SY', r'\bSyria(?:n Arab Republic)?\b')]:
        if re.search(pattern, area) and code not in entry['groups']:
            entry['groups'].append(code)
    if areas.get(entry['id'], '').startswith(('Europe ', 'Europe -')) and 'europe' not in entry['groups']:
        entry['groups'].append('europe')
for group in visible:
    assert any(group['id'] in e['groups'] for e in data['entries']), group
assert len({g['id'] for g in visible}) == len(visible)
data['allGroups'] = data['groups']
data['groups'] = visible
data['displayGroupsSource'] = 'Geographic labels/order observed in reference UI on 2026-12-03; CRS definitions from PROJ/EPSG'
args.output.write_text(json.dumps(data, ensure_ascii=False, separators=(',', ':')))
print(f'{len(visible)} country/region sections + WORLD/UTM ZONES/POLAR; {len(data["entries"])} CRS retained for offline identifiers.')
