"""Read-only check of a ShellStorm2 six-layer, eight-view pixel monster (Pillow)."""
import argparse
import ast
import json
import sys
from pathlib import Path

from PIL import Image, ImageStat


VIEWS = "S SE E NE N NW W SW".split()
BONES = "Core Head FootL FootR ArmL ArmR".split()
LAYERS = (2, 1, 5, 6, 3, 4)  # Nano Banana 3 output numbers in skeleton order


def require(ok, message):
    if not ok:
        raise ValueError(message)


def png(path, size=None):
    image = Image.open(path)
    require(image.format == "PNG" and image.mode == "RGBA", f"{path}: expected RGBA PNG")
    require(not size or image.size == size, f"{path}: {image.size}, expected {size}")
    require(image.getextrema()[3] == (0, 255), f"{path}: missing transparency or opaque pixels")
    return image


def draw_order(path):
    # Read the packer's literal draw order without importing or running it.
    if path.is_file():
        for stmt in ast.parse(path.read_text("utf-8-sig")).body:
            if isinstance(stmt, ast.Assign) and any(getattr(t, "id", "") == "ORDER" for t in stmt.targets):
                return ast.literal_eval(stmt.value)
    return None


def check(root, name):
    src = root / "art_source/enemies/cyber_pixels" / name
    dst = root / "assets/art/pixel" / name
    rig = json.loads((dst / "rig.json").read_text("utf-8"))
    order = draw_order(src / "build.py")
    cell = rig["cell"]
    require(type(cell) is int and cell == 128, "expected 128 px cells")
    require(rig["bones"] == BONES, f"expected bones {BONES}")
    require([f["label"] for f in rig["faces"]] == VIEWS, f"expected views {VIEWS}")
    ox, oy = rig["origin"]
    require(0 <= ox < cell and 0 < rig["height"] <= oy < cell, "invalid ground origin or height")
    with png(src / "turn.png") as turn:
        size = turn.size
        w, h = turn.width // 4, turn.height // 2
        require(size == (4*w, 2*h) and w*108 == h*96, "turn.png: expected 4x2 grid of 8:9 cells")
        areas = []
        for i, label in enumerate(VIEWS):
            x, y = i % 4 * w, i // 4 * h
            areas.append(sum(turn.crop((x, y, x+w, y+h)).getchannel("A").histogram()[128:]))
            require(areas[-1], f"{label}: empty view")

    atlas = (cell * 8, cell * 6)
    with png(dst / "color.png", atlas) as color, png(dst / "normal.png", atlas) as normal:
        alpha = color.getchannel("A")
        require(alpha.tobytes() == normal.getchannel("A").tobytes(), "normal alpha differs from color")
        require(ImageStat.Stat(normal.getchannel("B"), mask=alpha).extrema[0][0] > 128,
                "invalid tangent-space normal, expected positive Z")

    for i, face in enumerate(rig["faces"]):
        ids = [p["joint"] for p in face["parts"]]
        require(all(type(j) is int for j in ids) and sorted(ids) == list(range(6)),
                f"{VIEWS[i]}: missing or duplicate joint")
        require(order is None or ids == order[i], f"{VIEWS[i]}: draw order differs from build.py")

    for joint, layer in enumerate(LAYERS):
        with png(src / f"layers-{layer}.png", size) as sheet:
            for i, face in enumerate(rig["faces"]):
                tag = f"{VIEWS[i]} {BONES[joint]} (layers-{layer}.png)"
                part = next(p for p in face["parts"] if p["joint"] == joint)
                l, t, r, b = part["box"]
                px, py = part["pivot"]
                require(all(type(n) is int for n in part["box"] + part["pivot"]), f"{tag}: non-integer coordinates")
                require(0 < l < r < cell-1 and 0 < t < b < cell-1, f"{tag}: missing cell gutter")
                require(l <= px < r and t <= py < b, f"{tag}: pivot outside box")
                x, y = i * cell, joint * cell
                packed = alpha.crop((x, y, x+cell, y+cell))
                require(packed.getbbox() == (l, t, r, b), f"{tag}: wrong atlas cell or box")
                # Compare silhouettes after the packer's filter, ignoring per-view translation.
                x, y = i % 4 * w, i // 4 * h
                original = sheet.crop((x, y, x+w, y+h))
                require(sum(original.getchannel("A").histogram()[128:]) < areas[i], f"{tag}: check turn.png and layer contents")
                tile = original.resize((96, 108), Image.Resampling.LANCZOS)
                mask = tile.getchannel("A").point(lambda a: 255 if a >= 128 else 0)
                bounds = mask.getbbox()
                require(bounds, f"{tag}: empty source")
                expected = mask.crop(bounds)
                require(expected.size == (r-l, b-t) and expected.tobytes() == packed.crop(part["box"]).tobytes(),
                        f"{tag}: source and packed silhouettes differ")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=Path.cwd(), help="ShellStorm2 project root")
    parser.add_argument("--id", default="zombie8", help="asset folder name")
    args = parser.parse_args()
    try:
        check(args.root, args.id)
    except (OSError, SyntaxError, ValueError, TypeError, KeyError, IndexError) as exc:
        sys.exit(f"FAIL {args.id}: {exc}")
    print(f"PASS {args.id}: 8 views x 6 bones, 48 source masks, pivots, color/normal atlas")
