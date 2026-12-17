"""Builds every M2 model, runs the art checks and exports .glb files.

Run headless:
  blender -b --factory-startup --python art_src/build_all.py
Writes assets/models/*.glb, assets/palette.png and assets/models/art_report.json.
Exits non-zero if any model fails a check.
"""
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import bpy  # noqa: E402

import buildings  # noqa: E402
import checks  # noqa: E402
import brute  # noqa: E402
import courier  # noqa: E402
import grunt  # noqa: E402
import npc  # noqa: E402
import props  # noqa: E402
import shooter  # noqa: E402
import sydney  # noqa: E402
import cities_m6  # noqa: E402
import vehicles  # noqa: E402
import classes_m8  # noqa: E402
import palette  # noqa: E402

ROOT = os.path.dirname(HERE)
OUT = os.path.join(ROOT, "assets", "models")


def clear_scene():
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    for mesh in list(bpy.data.meshes):
        bpy.data.meshes.remove(mesh)


def export(model):
    clear_scene()
    objs = model.build_objects()
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs.values():
        o.select_set(True)
    path = os.path.join(OUT, model.name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True,
                              export_yup=True, export_texcoords=True, export_normals=True,
                              export_materials="NONE", export_vertex_color="NONE")
    return path


def main():
    os.makedirs(OUT, exist_ok=True)
    checks.self_test()
    palette.write_png(os.path.join(ROOT, "assets", "palette.png"))
    builders = [courier.build, grunt.build, shooter.build, brute.build] + npc.ALL + props.ALL + buildings.ALL + sydney.ALL + cities_m6.ALL + vehicles.ALL + classes_m8.ALL
    results, failed = {}, False
    for build in builders:
        model = build()
        result = checks.report(model)
        export(model)
        results[model.name] = result
        status = "OK" if not result["problems"] else "FAIL"
        print("ART %-10s %-5s %4d tris  %3d parts  %s" % (
            model.name, status, result["tris"], result["parts"], "; ".join(result["problems"])))
        failed = failed or bool(result["problems"])
    with open(os.path.join(OUT, "art_report.json"), "w") as f:
        json.dump(results, f, indent=2, sort_keys=True)
    sys.exit(1 if failed else 0)


main()
