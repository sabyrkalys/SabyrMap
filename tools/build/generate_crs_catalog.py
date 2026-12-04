#!/usr/bin/env python3
"""Generate the offline CRS picker from PROJ/EPSG, never from another app.

uv run --with pyproj==3.7.2 --with babel==2.19.0 tools/build/generate_crs_catalog.py \
  --output catalog.json --samples samples.json
Runtime compatibility is verified separately against proj4dart before packaging.
"""
import argparse
import concurrent.futures
import json
import math
import re
import warnings
from pathlib import Path

import babel
from babel import Locale
from babel.core import get_global
import pyproj
from pyproj import CRS
from pyproj.database import get_database_metadata, query_crs_info
from pyproj.enums import TransformDirection
from pyproj.transformer import TransformerGroup

warnings.filterwarnings('ignore', category=UserWarning)


def countries():
    english = Locale('en').territories
    aliases = {
        'US': ['USA', 'United States of America'], 'GB': ['UK', 'Great Britain'],
        'RU': ['Russian Federation'], 'TR': ['Turkey'], 'CZ': ['Czech Republic'],
        'CI': ["Cote d'Ivoire", 'Ivory Coast'], 'CD': ['Democratic Republic of the Congo', 'Congo DR', 'Zaire'],
        'CG': ['Congo'], 'KR': ['Korea, Republic of', 'Republic of Korea'], 'KP': ['North Korea'],
        'SZ': ['Swaziland'], 'MM': ['Burma'], 'MK': ['Macedonia', 'FYROM'], 'CV': ['Cape Verde'],
        'TL': ['East Timor', 'Timor Leste'], 'PS': ['Palestine'], 'IR': ['Iran'], 'TW': ['Taiwan'],
        'AG': ['Antigua'], 'KN': ['St Kitts and Nevis', 'St. Kitts'], 'LC': ['St Lucia', 'St. Lucia'],
        'VC': ['St Vincent', 'St. Vincent'], 'VN': ['Viet Nam'], 'BO': ['Bolivia'], 'VE': ['Venezuela'],
        'LA': ['Lao', 'Laos'], 'TZ': ['Tanzania'], 'FM': ['Micronesia'], 'SY': ['Syria'],
        'BN': ['Brunei'], 'RE': ['Reunion'], 'ST': ['Sao Tome and Principe'],
    }
    result = {}
    for code, name in english.items():
        if len(code) != 2 or not code.isalpha() or code in {'EU', 'UN', 'ZZ', 'QO', 'EZ'}:
            continue
        label = name.upper()
        for lang, info in sorted(get_global('territory_languages').get(code, {}).items(),
                                 key=lambda v: -v[1].get('population_percent', 0)):
            if info.get('official_status') not in {'official', 'de_facto_official'}:
                continue
            try:
                native = Locale.parse(lang).territories.get(code)
                if native and native.upper() not in label.split(' · '):
                    label += ' · ' + native.upper()
            except (ValueError, KeyError, babel.core.UnknownLocaleError):
                pass
        names = [name, *aliases.get(code, [])]
        # A leading country wins over subdivision names later in the description.
        patterns = [re.compile(r'(?<!\w)' + re.escape(n).replace(r'\&', '(?:&|and)') + r'(?!\w)', re.I) for n in names]
        result[code] = (name, label, patterns)
    return result


COUNTRIES = countries()


def country_ids(area):
    prefix = area.split(' - ')[0]
    leading = [code for code, (_, _, patterns) in COUNTRIES.items()
               if any(p.match(prefix) for p in patterns)]
    if leading and ';' not in area:
        return leading
    return [code for code, (_, _, patterns) in COUNTRIES.items() if any(p.search(area) for p in patterns)]


def numeric_step(step):
    return {m[0]: m[1] for m in re.findall(r'\+(\w+)=([^\s]+)', step)}


def generate(info):
    try:
        crs = CRS.from_authority(info.auth_name, info.code)
        geographic = crs.is_geographic
        if len(crs.axis_info) != 2:
            return None
        definition = crs.to_proj4()
        if not definition:
            return None
        datum = crs.geodetic_crs.datum.name
        if '+a=' not in definition and '+b=' not in definition:
            ellipsoid = crs.ellipsoid
            definition += f' +a={ellipsoid.semi_major_metre:.16g} +b={ellipsoid.semi_minor_metre:.16g}'
        if not geographic and '+to_meter=' not in definition:
            definition += f' +to_meter={crs.axis_info[0].unit_conversion_factor:.16g}'
        area = info.area_of_use
        if area is None:
            return None
        groups = country_ids(area.name)
        code = int(info.code)
        utm = (32601 <= code <= 32660) or (32701 <= code <= 32760)
        polar = any(word in crs.name.lower() for word in ('polar stereographic', ' / ups '))
        if utm:
            groups = ['utm']
        elif polar:
            groups = ['polar']
        elif not groups or code in {4326, 3857, 3395}:
            return None
        entry = {
            'id': f'{info.auth_name}:{info.code}', 'name': crs.name,
            'datum': datum, 'unit': crs.axis_info[0].unit_name,
            'geographic': geographic, 'northFirst': crs.axis_info[0].direction == 'north',
            'degreesPerUnit': crs.axis_info[0].unit_conversion_factor * 180 / math.pi if geographic else 1,
            'definition': definition, 'deprecated': info.deprecated,
            'area': [area.west, area.south, area.east, area.north],
            'groups': groups,
        }
        transformers = TransformerGroup(crs, 4326, always_xy=True, allow_ballpark=False).transformers
        chosen = None
        for transform in transformers:
            pipeline = transform.to_proj4() or ''
            steps = pipeline.split('+step')
            helmert_steps = [s for s in steps if '+proj=helmert' in s or '+proj=molobadekas' in s]
            helmert = [numeric_step(s) for s in helmert_steps]
            # Grid files, dynamic datums and non-Helmert geographic offsets must not
            # silently turn into a zero-shift transformation on the device.
            if any(token in pipeline for token in ('+proj=hgridshift', '+proj=vgridshift', '+proj=deformation',
                                                   '+proj=molodensky', '+proj=horner', '+proj=geogoffset', '+t_epoch=')):
                continue
            if len(helmert) > 1 or any(k in h for h in helmert for k in ('dx', 'dy', 'dz', 'drx', 'dry', 'drz', 'ds')):
                continue
            if transform.accuracy < 0:
                continue
            chosen = transform
            if helmert:
                h = helmert[0]
                values = [float(h.get(k, 0)) for k in ('x', 'y', 'z', 'rx', 'ry', 'rz', 's')]
                if h.get('convention') == 'coordinate_frame':
                    values[3:6] = [-v for v in values[3:6]]
                if h.get('proj') == 'molobadekas':
                    px, py, pz = (float(h.get(k, 0)) for k in ('px', 'py', 'pz'))
                    rx, ry, rz = (v * math.pi / 648000 for v in values[3:6])
                    m = 1 + values[6] / 1e6
                    values[:3] = [values[0] + px - m * (px - rz * py + ry * pz),
                                  values[1] + py - m * (rz * px + py - rx * pz),
                                  values[2] + pz - m * (-ry * px + rx * py + pz)]
                if '+inv' in helmert_steps[0].split('+proj=')[0]:
                    x, y, z = values[:3]
                    rx, ry, rz = (v * math.pi / 648000 for v in values[3:6])
                    m = 1 / (1 + values[6] / 1e6)
                    values[:3] = [-m * (x + rz * y - ry * z), -m * (-rz * x + y + rx * z), -m * (ry * x - rx * y + z)]
                    values[3:6] = [-v for v in values[3:6]]
                    values[6] = (m - 1) * 1e6
                definition = re.sub(r'\s+\+(?:towgs84|datum)=\S+', '', definition)
                definition += ' +towgs84=' + ','.join(format(v, '.12g') for v in values)
            break
        entry['definition'] = definition
        if chosen is None:
            entry['unavailable'] = 'datum'
            return entry, []
        entry['accuracy'] = chosen.accuracy
        west, south, east, north = entry['area']
        longitude = (west + east) / 2 if west <= east else ((west + east + 360) / 2 + 180) % 360 - 180
        latitude = min(85, max(-85, (south + north) / 2))
        if utm:
            longitude = ((code % 100) * 6 - 183)
            latitude = 35 if code < 32700 else -35
        if polar:
            latitude = 80 if north > 0 else -80
        samples = []
        for dl in (0, .05):
            lon, lat = longitude + dl, latitude + dl
            x, y = chosen.transform(lon, lat, direction=TransformDirection.INVERSE)
            a, b = chosen.transform(x, y)
            if all(math.isfinite(v) for v in (x, y, a, b)) and -90 <= b <= 90 and -180 <= a <= 180:
                samples.append({'lon': a, 'lat': b, 'x': x, 'y': y})
        if not samples:
            entry['unavailable'] = 'area'
        return entry, samples
    except (ValueError, RuntimeError, pyproj.exceptions.ProjError):
        return None


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output', type=Path, required=True)
    parser.add_argument('--samples', type=Path, required=True)
    args = parser.parse_args()
    infos = query_crs_info(auth_name='EPSG', pj_types=['PROJECTED_CRS', 'GEOGRAPHIC_2D_CRS'], allow_deprecated=True)
    entries, samples = [], {}
    with concurrent.futures.ThreadPoolExecutor(max_workers=6) as pool:
        for i, item in enumerate(pool.map(generate, infos)):
            if item:
                entry, points = item
                entries.append(entry)
                if points:
                    samples[entry['id']] = points
            if i % 500 == 0:
                print(f'{i}/{len(infos)}: {len(entries)} entries', flush=True)
    used = {country for entry in entries for country in entry['groups']}
    groups = [{'id': code, 'label': label, 'name': name}
              for code, (name, label, _) in sorted(COUNTRIES.items(), key=lambda item: item[1][0]) if code in used]
    data = {'schema': 1, 'source': 'PROJ/EPSG', 'epsg': get_database_metadata('EPSG.VERSION'),
            'proj': pyproj.proj_version_str, 'pyproj': pyproj.__version__, 'babel': babel.__version__,
            'groups': groups, 'entries': entries}
    args.output.write_text(json.dumps(data, ensure_ascii=False, separators=(',', ':')))
    args.samples.write_text(json.dumps(samples, separators=(',', ':')))
    print(f'Done: {len(entries)} CRS; {len(groups)} countries; {len(samples)} reference sets', flush=True)


if __name__ == '__main__':
    main()
