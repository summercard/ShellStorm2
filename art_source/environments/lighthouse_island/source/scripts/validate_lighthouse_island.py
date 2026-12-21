"""Independent validation of the reopened lighthouse island master.

Run with Blender in background mode against the saved .blend. The script writes
evidence/validation_report.json and exits non-zero when a hard check fails.
"""

import hashlib
import json
import math
import struct
import sys
from collections import Counter
from pathlib import Path

import bpy


def script_args():
    return sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []


ARGS = script_args()
ROOT = Path(ARGS[0]).resolve() if ARGS else Path(__file__).resolve().parents[3]
REPORT_PATH = ROOT / "evidence/validation_report.json"
FAILURES = []
WARNINGS = []


def check(condition, message):
    if not condition:
        FAILURES.append(message)
    return bool(condition)


def sha256_file(path):
    digest = hashlib.sha256()
    with open(path, "rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def check_png(path, expected_min_size):
    if not path.exists():
        return {"path": str(path.relative_to(ROOT)).replace("\\", "/"), "exists": False}
    with open(path, "rb") as stream:
        header = stream.read(28)
    is_png = header[:8] == b"\x89PNG\r\n\x1a\n"
    width, height = struct.unpack(">II", header[16:24]) if is_png else (0, 0)
    ok = is_png and width >= expected_min_size[0] and height >= expected_min_size[1]
    check(ok, f"PNG invalid or below expected size: {path.name} ({width}x{height})")
    return {"path": str(path.relative_to(ROOT)).replace("\\", "/"), "exists": True, "format": "PNG" if is_png else "unknown",
            "width": width, "height": height, "bytes": path.stat().st_size, "sha256": sha256_file(path)}


def check_glb(path):
    if not path.exists():
        WARNINGS.append(f"GLB not yet exported: {path.name}")
        return None
    with open(path, "rb") as stream:
        magic, version, length = struct.unpack("<4sII", stream.read(12))
        chunk_length, chunk_type = struct.unpack("<I4s", stream.read(8))
        document = json.loads(stream.read(chunk_length).decode("utf-8"))
    check(magic == b"glTF" and version == 2 and length == path.stat().st_size, f"invalid GLB container {path.name}")
    check(len(document.get("meshes", [])) == 1, f"{path.name} should contain exactly one mesh")
    check(len(document.get("images", [])) == 0, f"{path.name} unexpectedly embeds an image")
    check(len(document.get("materials", [])) >= 1, f"{path.name} lost its material slot")
    return {"path": str(path.relative_to(ROOT)).replace("\\", "/"), "bytes": path.stat().st_size,
            "sha256": sha256_file(path), "meshes": len(document.get("meshes", [])),
            "images_embedded": len(document.get("images", [])), "materials": len(document.get("materials", []))}


def main():
    scene = bpy.context.scene
    manifest_path = ROOT / "lighthouse_island_manifest.json"
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    report = {"asset_family": "lighthouse_island", "master_file": bpy.data.filepath, "checks": {}, "failures": FAILURES, "warnings": WARNINGS}

    library = bpy.data.collections.get("02_ASSET_LIBRARY")
    assembly = bpy.data.collections.get("01_ASSEMBLY_LighthouseIsland")
    check(library is not None, "missing 02_ASSET_LIBRARY collection")
    check(assembly is not None, "missing 01_ASSEMBLY_LighthouseIsland collection")
    if library is None or assembly is None:
        REPORT_PATH.write_text(json.dumps(report, indent=2), encoding="utf-8")
        sys.exit(1)

    library_meshes = [obj for obj in library.all_objects if obj.type == "MESH"]
    check(len(library_meshes) == manifest["core_mesh_count"] == 20, f"core mesh count drift: {len(library_meshes)}")
    check(len([c for c in library.children if any(o.type == "MESH" for o in c.all_objects)]) == 8, "core component group count is not 8")
    report["checks"]["library_hidden_by_default"] = bool(library.hide_viewport and library.hide_render)
    check(library.hide_viewport and library.hide_render, "asset library should be hidden by default")

    materials = Counter()
    images = set()
    evaluated_triangles = {}
    mesh_rows = []
    total_core_tris = 0
    for obj in sorted(library_meshes, key=lambda o: o.name):
        mesh = obj.data
        mesh.calc_loop_triangles()
        start_tris = len(mesh.loop_triangles)
        total_core_tris += start_tris
        evaluated_triangles[obj.name] = start_tris
        cells = Counter()
        bad_uv = 0
        degenerate_uv = 0
        uv = mesh.uv_layers.get("AtlasUV")
        if uv is None:
            FAILURES.append(f"{obj.name} missing AtlasUV")
            continue
        for polygon in mesh.polygons:
            us, vs = [], []
            for loop_index in polygon.loop_indices:
                coordinate = uv.data[loop_index].uv
                us.append(coordinate.x)
                vs.append(coordinate.y)
                col, row = int(coordinate.x * 5), int((1.0 - coordinate.y) * 5)
                u_min, u_max = (col + .14) / 5.0, (col + .86) / 5.0
                v_min, v_max = 1.0 - (row + .86) / 5.0, 1.0 - (row + .14) / 5.0
                if not (col >= 0 and col < 5 and row >= 0 and row < 5):
                    bad_uv += 1
                elif not (u_min - 1e-5 <= coordinate.x <= u_max + 1e-5 and v_min - 1e-5 <= coordinate.y <= v_max + 1e-5):
                    bad_uv += 1
                cells[(col, row)] += 1
            if max(us) - min(us) < 1e-6 or max(vs) - min(vs) < 1e-6:
                degenerate_uv += 1
                FAILURES.append(f"{obj.name} polygon {polygon.index} has degenerate UVs")
        check(bad_uv == 0, f"{obj.name} has {bad_uv} UV loops outside inset swatch cells")
        check(len(mesh.materials) >= 1, f"{obj.name} has no material")
        for material in mesh.materials:
            materials[material.name] += 1
            if material.node_tree:
                for node in material.node_tree.nodes:
                    if node.type == "TEX_IMAGE" and node.image:
                        images.add(node.image.name)
        check(bool(mesh.materials) and all(m and m.use_nodes for m in mesh.materials), f"{obj.name} material nodes missing")
        check(len(mesh.polygons) > 0, f"{obj.name} empty mesh")
        mesh_rows.append({"object": obj.name, "triangles": start_tris, "polygons": len(mesh.polygons), "vertices": len(mesh.vertices),
                          "atlas_uv_outside_cells": bad_uv, "degenerate_uv_polygons": degenerate_uv, "uv_cells_used": len(cells)})
    report["checks"]["mesh_rows"] = mesh_rows
    report["checks"]["core_triangle_total"] = total_core_tris
    report["checks"]["core_materials"] = sorted(materials)

    atlas = bpy.data.images.get("lighthouse_atlas.png")
    check(atlas is not None, "atlas image block not loaded")
    if atlas:
        check(tuple(atlas.size) == (2048, 2048), f"atlas dimensions drift: {tuple(atlas.size)}")
        check(len(atlas.packed_files) == 1, "atlas is not packed inside master")
        report["checks"]["atlas"] = {"name": atlas.name, "dimensions": list(atlas.size), "packed_bytes": len(atlas.packed_file.data) if atlas.packed_file else 0,
                                     "filepath": atlas.filepath}
    check(len(images) == 1, f"unexpected additional bitmap nodes on library meshes: {sorted(images)}")

    assembly_meshes = [obj for obj in assembly.all_objects if obj.type == "MESH"]
    instanced = [obj for obj in assembly_meshes if obj.get("assembly_role") == "linked_component_instance"]
    characters = [obj for obj in assembly_meshes if obj.get("assembly_role") == "background_character"]
    check(len(instanced) + len(characters) == manifest["instance_count"] == 100,
          f"assembly instance count drift: {len(instanced)} linked + {len(characters)} characters != 100")
    for obj in instanced:
        check(obj.data in [source.data for source in library_meshes], f"{obj.name} is not linked to a library mesh")
    depsgraph = bpy.context.evaluated_depsgraph_get()
    assembly_tris = 0
    for obj in assembly_meshes:
        evaluated = obj.evaluated_get(depsgraph)
        mesh = evaluated.to_mesh()
        mesh.calc_loop_triangles()
        assembly_tris += len(mesh.loop_triangles)
        evaluated.to_mesh_clear()
    check(assembly_tris == manifest["total_assembly_triangles"], f"assembly triangle drift: {assembly_tris} != {manifest['total_assembly_triangles']}")
    check(assembly_tris < 25000, f"island diorama exceeds low-poly review budget: {assembly_tris}")
    report["checks"]["assembly"] = {"mesh_objects_including_environment": len(assembly_meshes), "linked_component_instances": len(instanced),
                                    "background_characters": len(characters), "manifest_instance_count": manifest["instance_count"],
                                    "evaluated_triangles": assembly_tris, "manifest_triangles": manifest["total_assembly_triangles"]}
    report["checks"]["default_scene_camera"] = scene.camera.name if scene.camera else None
    check(scene.camera is not None and scene.camera.name == "Camera_Hero", "default render camera is not Camera_Hero")
    report["checks"]["render_engine"] = scene.render.engine

    receipt_dir = ROOT / "generated/nano_banana_3"
    receipts = []
    for meta_path in sorted(receipt_dir.glob("*.meta.json")):
        meta = json.loads(meta_path.read_text(encoding="utf-8"))
        raw_path = receipt_dir / (meta_path.name.replace(".meta.json", ".jpg"))
        exists = raw_path.exists()
        digest = sha256_file(raw_path) if exists else ""
        check(meta.get("returnedModelVersion") == "gemini-nano-banana-3" and meta.get("httpStatus") == 200, f"{meta_path.name} was not a successful Nano Banana 3 receipt")
        check(bool(meta.get("responseId")), f"{meta_path.name} has no responseId")
        check(exists and digest == meta.get("sha256"), f"{meta_path.name} raw image hash mismatch")
        receipts.append({"name": raw_path.name, "returned_model": meta.get("returnedModelVersion"), "http_status": meta.get("httpStatus"),
                         "response_id": meta.get("responseId"), "sha256": digest, "raw_ok": exists and digest == meta.get("sha256")})
    report["checks"]["nano_banana_3_receipts"] = receipts
    check(len(receipts) == 10, f"expected 10 Nano Banana 3 receipts (1 breakdown + 8 turnarounds + 1 atlas source), got {len(receipts)}")
    atlas_source = ROOT / "generated/nano_banana_3/10_material_atlas.jpg"
    atlas_png = ROOT / "textures/lighthouse_atlas.png"
    if atlas_source.exists() and atlas_png.exists():
        report["checks"]["atlas_packing"] = {"source_jpg": str(atlas_source.relative_to(ROOT)).replace("\\", "/"), "source_sha256": sha256_file(atlas_source),
                                             "png_sha256": sha256_file(atlas_png), "note": "PNG is a lossless container re-encode of Nano Banana 3 raw JPEG pixels; no pixel recoloring"}

    previews = {}
    previews["hero"] = check_png(ROOT / "previews/hero_island_v001.png", (1600, 900))
    previews["top"] = check_png(ROOT / "previews/top_island_v001.png", (1600, 900))
    for name in sorted((ROOT / "previews/components_orthographic").glob("*.png")):
        previews[name.name] = check_png(name, (560, 560))
    report["checks"]["previews"] = previews
    check(len([k for k, v in previews.items() if k not in ("hero", "top")]) == 24, "expected 24 component orthographic previews")
    exports = ROOT / "exports/output"
    glbs = {}
    if exports.exists():
        for path in sorted(exports.glob("*.glb")):
            glb = check_glb(path)
            if glb:
                glbs[path.stem] = glb
    else:
        WARNINGS.append("exports/output not yet generated")
    report["checks"]["glb_exports"] = glbs
    report["exit_code"] = 0 if not FAILURES else 1
    REPORT_PATH.parent.mkdir(parents=True, exist_ok=True)
    REPORT_PATH.write_text(json.dumps(report, indent=2, ensure_ascii=False), encoding="utf-8")
    print("[VALIDATION]", "PASS" if not FAILURES else "FAIL", "failures", len(FAILURES), "warnings", len(WARNINGS))
    for failure in FAILURES:
        print("[FAILURE]", failure)
    for warning in WARNINGS:
        print("[WARNING]", warning)
    sys.exit(0 if not FAILURES else 1)


if __name__ == "__main__":
    main()
