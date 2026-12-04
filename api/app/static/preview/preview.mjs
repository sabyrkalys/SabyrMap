import {Map, Marker, NavigationControl, setWorkerUrl} from './vendor/maplibre-gl.mjs';
import {readPoint} from './point.mjs';

setWorkerUrl(new URL('./vendor/maplibre-gl-worker.mjs', import.meta.url).href);

// Following another point link in the same tab must replace the current point.
window.addEventListener('hashchange', () => window.location.reload());

const point = readPoint(window.location.hash);
const status = document.getElementById('status');
if (point) {
  const text = `${point.latitude.toFixed(7)}, ${point.longitude.toFixed(7)}`;
  document.getElementById('coordinates').textContent = text;
  document.getElementById('actions').hidden = false;
  document.getElementById('open-map').href = `geo:${point.latitude},${point.longitude}`;
  document.getElementById('map').hidden = false;
  document.getElementById('copy').addEventListener('click', async () => {
    try {
      await navigator.clipboard.writeText(text);
      status.textContent = 'Координаты скопированы в буфер обмена.';
    } catch (_) {
      status.textContent = 'Выделите координаты выше и скопируйте их.';
    }
  });
  status.textContent = 'Загрузка карты…';
  try {
    const response = await fetch(new URL('style.json', window.location.href));
    if (!response.ok) throw new Error('Map unavailable');
    const map = new Map({
      container: 'map', style: await response.json(),
      center: [point.longitude, point.latitude], zoom: point.zoom, maxZoom: 22,
      attributionControl: true,
    });
    new Marker({color: '#c53932'}).setLngLat([point.longitude, point.latitude]).addTo(map);
    map.addControl(new NavigationControl(), 'top-right');
    map.once('load', () => { status.textContent = ''; });
    map.on('error', () => {
      if (!map.isStyleLoaded()) status.textContent = 'Карта пока недоступна. Координаты можно скопировать или открыть в приложении карт.';
    });
  } catch (_) {
    status.textContent = 'Карта пока недоступна. Координаты можно скопировать или открыть в приложении карт.';
  }
} else if (window.location.hash) {
  status.textContent = 'В ссылке указаны некорректные координаты.';
}
