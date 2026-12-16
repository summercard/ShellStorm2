"""Isolate one component from the v023 master into a source-only .blend."""
from __future__ import annotations
import argparse
from pathlib import Path
import bpy


def args():
    p = argparse.ArgumentParser()
    p.add_argument("--master", type=Path, required=True)
    p.add_argument("--out", type=Path, required=True)
    p.add_argument("--slug", required=True)
    return p.parse_args()


def main():
    a = args()
    bpy.ops.wm.open_mainfile(filepath=str(a.master), load_ui=False)
    target = bpy.data.collections.get(f"Component_{a.slug}")
    if target is None:
        raise RuntimeError(f"missing collection Component_{a.slug}")
    # Keep only this component's objects and its collection; remove preview/reference data.
    keep = set(target.objects)
    for obj in list(bpy.data.objects):
        if obj not in keep:
            bpy.data.objects.remove(obj, do_unlink=True)
    # Detach target from the master root and make it the sole child of the scene root.
    for parent in list(bpy.data.collections):
        if any(child == target for child in parent.children):
            parent.children.unlink(target)
    for col in list(bpy.data.collections):
        if col != target:
            bpy.data.collections.remove(col, do_unlink=True)
    bpy.context.scene.collection.children.link(target)
    bpy.context.scene.name = f"PACKAGE_{a.slug}_v023"
    bpy.context.scene["source_only"] = True
    bpy.context.scene["component_slug"] = a.slug
    bpy.context.scene["formal_scene_assembly"] = False
    bpy.context.scene["runtime_integrated"] = False
    a.out.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(a.out))
    print(f"PACKAGE_OK {a.slug} {a.out}")


if __name__ == "__main__":
    main()
