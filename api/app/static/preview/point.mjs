export function readPoint(fragment) {
  const params = new URLSearchParams(fragment.replace(/^#/, ''));
  if (!params.has('lat') || !params.has('lon')) return null;
  const latitude = Number(params.get('lat'));
  const longitude = Number(params.get('lon'));
  const zoom = params.has('z') ? Number(params.get('z')) : 12;
  if ([latitude, longitude, zoom].some(v => !Number.isFinite(v)) ||
      params.get('lat').trim() === '' || params.get('lon').trim() === '' ||
      (params.has('z') && params.get('z').trim() === '') ||
      Math.abs(latitude) > 90 || Math.abs(longitude) > 180 || zoom < 0 || zoom > 22) return null;
  return {latitude, longitude, zoom};
}
