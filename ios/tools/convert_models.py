"""Optional: convert existing glTF assets to SceneKit-supported Wavefront OBJ with Blender.

Run: blender -b --python ios/tools/convert_models.py
"""
import bpy
from pathlib import Path

root = Path.cwd()
destination = root / 'ios' / 'Resources' / 'Models'
destination.mkdir(parents=True, exist_ok=True)

for name, source in [
    ('plane', root / 'assets' / 'B737.flightgear.glb'),
    ('a320', root / 'assets' / 'A320_nologo.glb'),
    ('a321', root / 'assets' / 'A321.external.glb'),
    ('b744', root / 'assets' / 'B744.external.glb'),
    ('atr72', root / 'assets' / 'ATR72.external.glb'),
    ('f18', root / 'assets' / 'F18.external.glb'),
    ('b787', root / 'assets' / 'B787_nologo.glb'),
    ('a350', root / 'assets' / 'A350_nologo.glb'),
    ('a380', root / 'assets' / 'A380_nologo.glb'),
    ('e190', root / 'assets' / 'E190.external.glb'),
    ('a220', root / 'assets' / 'A220.external.glb'),
    ('dash8', root / 'assets' / 'DH8D.blob.glb'),
    ('concorde', root / 'assets' / 'Concorde.flightgear.glb'),
    ('f16', root / 'assets' / 'F16.external.glb'),
    ('car', root / 'ios' / 'tools' / 'car-no-ktx.glb'),
    ('sedan', root / 'ios' / 'tools' / 'sedan-no-ktx.glb'),
    ('hatchback', root / 'ios' / 'tools' / 'hatchback-no-ktx.glb'),
    ('suv', root / 'ios' / 'tools' / 'suv-no-ktx.glb')
]:
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.object.delete(use_global=False)
    for old_material in list(bpy.data.materials):
        bpy.data.materials.remove(old_material)
    for old_image in list(bpy.data.images):
        bpy.data.images.remove(old_image)
    try:
        bpy.ops.import_scene.gltf(filepath=str(source))
    except RuntimeError as error:
        print('Skipping unsupported glTF:', source.name, error)
        continue
    for index, asset in enumerate(bpy.data.images):
        if asset.source != 'FILE':
            continue
        asset.filepath_raw = str(destination / f'{name}-texture-{index}.png')
        asset.file_format = 'PNG'
        try:
            asset.save()
            print('Saved embedded texture', asset.filepath_raw)
        except RuntimeError as error:
            print('Texture unavailable:', error)
    # SceneKit reads OBJ meshes and companion MTL files without any WebView.
    bpy.ops.wm.obj_export(filepath=str(destination / f'{name}.obj'),
                          export_selected_objects=False, export_materials=True,
                          path_mode='RELATIVE',
                          export_triangulated_mesh=True)
    mtl_path = destination / f'{name}.mtl'
    if mtl_path.exists():
        # Blender sometimes emits absolute relative paths based on the source
        # scene hierarchy; SceneKit expects a filename beside the MTL.
        import re
        content = mtl_path.read_text()
        content = re.sub(r'(?m)^(map_\w+\s+)([^\n/\\]+[/\\])+', r'\1', content)
        mtl_path.write_text(content)
    print('Converted', source.name, '->', name + '.obj')
