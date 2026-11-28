"""Optional: convert existing glTF assets to SceneKit-supported Wavefront OBJ with Blender.

Run: blender -b --python ios/tools/convert_models.py
"""
import bpy
from pathlib import Path

root = Path.cwd()
destination = root / 'ios' / 'Resources' / 'Models'
destination.mkdir(parents=True, exist_ok=True)

for name, source in [('plane', root / 'assets' / 'B737_nologo.glb'),
                     ('car', root / 'ios' / 'tools' / 'car-no-ktx.glb')]:
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.object.delete(use_global=False)
    bpy.ops.import_scene.gltf(filepath=str(source))
    # SceneKit reads OBJ meshes and companion MTL files without any WebView.
    bpy.ops.wm.obj_export(filepath=str(destination / f'{name}.obj'),
                          export_selected_objects=False, export_materials=True,
                          export_triangulated_mesh=True)
    print('Converted', source.name, '->', name + '.obj')
