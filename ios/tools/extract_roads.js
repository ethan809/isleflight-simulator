// Reuse the already checked-in Scottish road centerlines for the native game.
// Run from the repository root: node ios/tools/extract_roads.js
const fs = require('node:fs');
const input = fs.readFileSync('index.html', 'utf8');
const marker = 'const realHighlandRoads=';
const start = input.indexOf(marker) + marker.length;
if (start < marker.length) throw new Error('Road source not found');
const end = input.indexOf(';', start);
const centerlines = JSON.parse(input.slice(start, end));
const origin = [113276, 78830];
const radius = 7200;
const roads = centerlines.filter((line) => {
  for (let i = 3; i < line.length; i += 2) {
    if (Math.hypot(line[1] + line[i] - origin[0], line[2] + line[i+1] - origin[1]) < radius) return true;
  }
  return false;
}).map((line) => ({
  kind: line[0],
  points: Array.from({ length: (line.length - 3) / 2 }, (_, i) => [
    Math.round((line[1] + line[3 + i * 2] - origin[0]) * 10) / 10,
    Math.round((line[2] + line[4 + i * 2] - origin[1]) * 10) / 10
  ])
}));
const output = { origin, roads };
fs.mkdirSync('ios/Resources', { recursive: true });
fs.writeFileSync('ios/Resources/wick-roads.json', JSON.stringify(output));
console.log(`Exported ${roads.length} Wick-area road centerlines (${fs.statSync('ios/Resources/wick-roads.json').size} bytes)`);

const buildingMarker = 'const realBuildingFootprints=';
const buildingStart = input.indexOf(buildingMarker) + buildingMarker.length;
const footprints = JSON.parse(input.slice(buildingStart, input.indexOf(';', buildingStart)));
const buildings = footprints.filter((building) => {
  const dx = building[0] - origin[0], dz = building[1] - origin[1];
  return Math.hypot(dx, dz) < radius && !(Math.abs(dx) < 690 && Math.abs(dz - 180) < 1700);
}).map((building) => ({
  h: building[2], kind: building[3],
  points: Array.from({ length: (building.length - 4) / 2 }, (_, i) => [
    Math.round((building[0] + building[4 + i * 2] - origin[0]) * 10) / 10,
    Math.round((building[1] + building[5 + i * 2] - origin[1]) * 10) / 10
  ])
}));
fs.writeFileSync('ios/Resources/wick-buildings.json', JSON.stringify({ buildings }));
console.log(`Exported ${buildings.length} real building footprints (${fs.statSync('ios/Resources/wick-buildings.json').size} bytes)`);

const demMarker = 'const highlandRaster=';
const rasterStart = input.indexOf(demMarker);
if (rasterStart < 0) throw new Error('Highland DEM not found');
const encodedStart = input.indexOf("data:'", rasterStart) + 6;
const encodedEnd = input.indexOf("'", encodedStart);
const dem = Buffer.from(input.slice(encodedStart, encodedEnd), 'base64');
if (dem.length !== 310 * 379 * 2) throw new Error(`Unexpected DEM size: ${dem.length}`);
fs.writeFileSync('ios/Resources/highland-dem.bin', dem);
console.log(`Exported original Mapzen/Natural Earth Highland elevation raster (${dem.length} bytes)`);
