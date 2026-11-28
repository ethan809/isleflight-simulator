// Blender's distro build has no KTX2 extension. Strip only the compressed
// texture references from a temporary glTF copy so we can export its geometry.
const fs = require('node:fs');
for (const [name, file] of [
  ['car', 'mid-engine-supercar.glb'],
  ['sedan', 'family-sedan.glb'],
  ['hatchback', 'five-door-hatchback.glb'],
  ['suv', 'mid-size-suv.glb']
]) {
  const src = fs.readFileSync(`assets/${file}`);
  const jsonSize = src.readUInt32LE(12);
  const json = JSON.parse(src.toString('utf8', 20, 20 + jsonSize));
  const binStart = 20 + jsonSize;
  const binSize = src.readUInt32LE(binStart);
  const bin = src.subarray(binStart, binStart + 8 + binSize);
  json.extensionsUsed = (json.extensionsUsed || []).filter(ext => ext !== 'KHR_texture_basisu');
  json.extensionsRequired = (json.extensionsRequired || []).filter(ext => ext !== 'KHR_texture_basisu');
  json.textures = [];
  json.images = [];
  json.samplers = [];
  for (const material of json.materials || []) {
    delete material.normalTexture;
    delete material.emissiveTexture;
    delete material.occlusionTexture;
    if (material.pbrMetallicRoughness) {
      delete material.pbrMetallicRoughness.baseColorTexture;
      delete material.pbrMetallicRoughness.metallicRoughnessTexture;
    }
    for (const ext of Object.values(material.extensions || {})) {
      for (const key of Object.keys(ext)) if (/Texture$/.test(key)) delete ext[key];
    }
  }
  const raw = Buffer.from(JSON.stringify(json));
  const padding = (4 - (raw.length % 4)) % 4;
  const jsonChunk = Buffer.concat([raw, Buffer.alloc(padding, 0x20)]);
  const result = Buffer.alloc(20 + jsonChunk.length + bin.length);
  result.write('glTF');
  result.writeUInt32LE(2, 4);
  result.writeUInt32LE(result.length, 8);
  result.writeUInt32LE(jsonChunk.length, 12);
  result.write('JSON', 16);
  jsonChunk.copy(result, 20);
  bin.copy(result, 20 + jsonChunk.length);
  fs.writeFileSync(`ios/tools/${name}-no-ktx.glb`, result);
  console.log(`Prepared ${name}: ${result.length} bytes`);
}
