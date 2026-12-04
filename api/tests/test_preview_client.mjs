import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readPoint} from '../app/static/preview/point.mjs';

test('preserves point signs, seven-digit precision and zoom', () => {
  assert.deepEqual(readPoint('#lat=-33.8600000&lon=-70.6600000&z=14'),
    {latitude: -33.86, longitude: -70.66, zoom: 14});
  assert.deepEqual(readPoint('#lat=0&lon=0&z=0'), {latitude: 0, longitude: 0, zoom: 0});
});

test('missing or invalid coordinates never create a false location', () => {
  for (const hash of ['', '#lat=1', '#lat=&lon=1', '#lat=91&lon=1', '#lat=1&lon=181',
    '#lat=NaN&lon=1', '#lat=1&lon=Infinity', '#lat=1&lon=2&z=', '#lat=1&lon=2&z=23',
    '#lat=<script>&lon=2']) assert.equal(readPoint(hash), null, hash);
});
