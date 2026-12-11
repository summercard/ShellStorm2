"""把一套外链贴图整体降采样到指定边长（默认 256），母版留在 art_source。

为什么单独一个脚本：业主会反复要求「全部改成 XXX」。降采样本身一行 resize，
但**母版必须留档**，否则下次要求「改回 512」就只能从运行贴图反向放大（画质不可逆）。
本脚本的母版目录是固定的，重复执行幂等。

    python tools/asset_pipeline/downscale_texture_set.py --size 256
"""

from __future__ import annotations

import argparse
import shutil
import sys
from pathlib import Path

from PIL import Image

PROJECT = Path(__file__).resolve().parents[2]
TEX_DIR = (
    PROJECT / "assets" / "art" / "environments" / "tower_zones" / "battle"
    / "components" / "common_components" / "floor_tile_5m" / "textures"
)
# 母版目录：第一次执行时的原始分辨率版本。`_1024` 后缀目录保持不动。
MASTER_DIR = (
    PROJECT / "art_source" / "environments" / "tower_zones" / "battle"
    / "source" / "common_components" / "floor_tile_5m" / "v007"
    / "source_textures_1024"
)

TEXTURES = [
    ("tex_env_battle_floor_tile_5m_r01_albedo.png", "env_battle_floor_tile_r01_albedo.png"),
    ("tex_env_battle_floor_tile_5m_r01_normal.png", "env_battle_floor_tile_r01_normal.png"),
    ("tex_env_battle_floor_tile_5m_r01_orm.png", "env_battle_floor_tile_r01_metallic_roughness.png"),
]


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--size", type=int, default=256)
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args()
    target = int(args.size)
    if target < 16 or target > 4096:
        print("尺寸不合理:", target)
        return 2

    MASTER_DIR.mkdir(parents=True, exist_ok=True)
    for name, master_name in TEXTURES:
        path = TEX_DIR / name
        if not path.is_file():
            print("缺失:", name)
            continue
        master = MASTER_DIR / master_name
        image = Image.open(path).convert("RGB")
        # 母版只存一次：若母版已存在且比当前大，用它当来源，避免反复缩水。
        if master.is_file():
            candidate = Image.open(master).convert("RGB")
            if candidate.width > image.width:
                image = candidate
        elif not args.dry_run:
            shutil.copy2(path, master)
            print("母版归档 ->", master.relative_to(PROJECT).as_posix())
        out = image
        if image.width != target:
            out = image.resize((target, target), Image.LANCZOS)
        if args.dry_run:
            print(f"[dry] {name}: {image.width} -> {target}")
            continue
        out.save(path, optimize=True)
        print(f"{name:48s} {image.width}->{target}  {path.stat().st_size:,} B")
    return 0


if __name__ == "__main__":
    sys.exit(main())
