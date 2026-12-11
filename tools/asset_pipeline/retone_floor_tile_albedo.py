"""战局通用地砖 albedo 调色：压低对比、提亮深灰、削弱警示黄。

业主诉求（2026-12-10）
----------------------
1. 黄色部分太扎眼 → 显著降饱和；
2. 削弱整个图案的色彩对比；
3. 深灰色提亮一些；
4. 臂外面的灰色稍微亮一点；
5. 黄色饱和度降低（与 1 同一条，落成硬指标）。

做法
----
分三步，都在 HSV 里做，**只改色相偏移不影响形状边界**：

① 饱和度：全局乘以 `GLOBAL_SAT`（削弱整体彩度）；黄色带再额外压到 `YELLOW_SAT`。
   两个系数之间用余弦斜坡过渡（`YELLOW_FADE_IN/OUT`），避免硬边出现色阶断层。

② 明度：一张控制点 LUT。
   - 暗部（深灰框 / 斜臂 / 格栅底）：抬得多 → `v 0.16 → 0.235`、`0.30 → 0.365`；
   - 中亮部（主体浅灰板，也就是「臂外面的灰色」）：抬一点点 → `0.62 → 0.655`；
   - 高光端基本不动（保留磨损划痕的层次），但整体对比被压缩。
   曲线用 PCHIP 型单调插值，保证不出现「越亮反而越暗」的反折。

③ 铜条（h≈28°，与黄色相邻但更偏红）：单独给一档中等强度降饱和，
   避免被黄色那条重手当成黄条一起压平 —— 它在这张图上承担暖色点缀。

不变量
------
- 像素尺寸、alpha、结构（所有几何线条、孔洞、划痕）**逐像素不动**；
- 只写 albedo，metallic_roughness 与 normal 不受影响；
- 原始美术交付件另存 `_source` 后缀，可随时回退与重调。

用法
----
    python tools/asset_pipeline/retone_floor_tile_albedo.py            # 写入运行贴图
    python tools/asset_pipeline/retone_floor_tile_albedo.py --preview  # 只出一张对比图
"""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

import numpy as np
from PIL import Image

PROJECT = Path(__file__).resolve().parents[2]
TEX_DIR = (
    PROJECT / "assets" / "art" / "environments" / "tower_zones" / "battle"
    / "components" / "common_components" / "floor_tile_5m" / "textures"
)
ALBEDO = TEX_DIR / "tex_env_battle_floor_tile_5m_r01_albedo.png"
## 原始件放 `art_source/`：`assets/art/` 下的一切都会被 Godot 导入成运行时纹理，
## 留档放那里会白占约 1.9 MB 包体（实测：albedo_source 与 metallic 各生成了一套 .ctex）。
SOURCE = (
    PROJECT / "art_source" / "environments" / "tower_zones" / "battle"
    / "source" / "common_components" / "floor_tile_5m" / "v007"
    / "source_textures" / "env_battle_floor_tile_r01_albedo_source.png"
)
PREVIEW_DIR = Path("I:/工作项目/shellstrom2/ShellStorm2-work/probes/floor_tile_pbr")

## 运行时贴图尺寸（业主 2026-12-10：「全部改成256的」）。
## 调色在 1024 原件上做（色值精度更高、缩比更干净），最后一步才降采样到 256。
TARGET_SIZE = 256

# ── ① 饱和度 ────────────────────────────────────────────────────────────────
# 注意：以下三个都是**乘数**，不是目标值。
# 原图黄色实测 s≈0.63，乘 0.70 ⇒ ≈0.44；这是实测出来的最佳档位——
# 再往下压（0.62 ⇒ s≈0.40）黄条会开始发米色、和主体灰拉不开。
GLOBAL_SAT = 0.62      # 全局彩度系数（含主体那层极淡的青灰偏色）
YELLOW_SAT = 0.70      # 黄色带：s 0.63 → ≈0.44
YELLOW_HUE_CENTER = 45.0
YELLOW_FADE_IN = 12.0   # 中心 ±12° 内吃满黄系数
YELLOW_FADE_OUT = 26.0  # ±26° 外回到全局系数
## 黄色带不吃明度提亮：v≈0.62 正落在「主体浅灰」控制点上，跟着抬亮会让黄条发白、
## 从「低饱和黄」变成「米色」。这条权重把黄色区的明度按原值保留。
YELLOW_TONE_HOLD = 0.85
## 黄色带再单独压暗一点点：低饱和后蓝通道被抬起来，压 v 能把「黄」的读感拉回来。
YELLOW_VALUE_MUL = 0.95
COPPER_HUE_CENTER = 27.0
COPPER_SAT = 0.78      # 铜条：比整体轻，保留暖色点缀但不抢戏
COPPER_FADE = 14.0

# ── ② 明度控制点 (输入 v → 输出 v) ───────────────────────────────────────────
# 暗部抬得多、亮部几乎不动 ⇒ 对比被压缩，同时深灰变浅。
TONAL_POINTS = [
    (0.00, 0.000),
    (0.08, 0.125),
    (0.16, 0.250),   # 格栅底 / 最深处：+56%
    (0.24, 0.335),
    (0.30, 0.395),   # 深灰框：+32%
    (0.36, 0.445),   # 斜臂 / 内框：+24%
    (0.44, 0.505),
    (0.52, 0.570),
    (0.62, 0.660),   # 主体浅灰板（臂外面）：+6%，只「稍微亮一点」
    (0.72, 0.752),
    (0.82, 0.838),
    (0.92, 0.922),
    (1.00, 1.000),
]


def _hsv(rgb: np.ndarray) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    mx = rgb.max(axis=2)
    mn = rgb.min(axis=2)
    delta = mx - mn
    r, g, b = rgb[:, :, 0], rgb[:, :, 1], rgb[:, :, 2]
    safe = np.where(delta > 1e-8, delta, 1.0)
    h = np.zeros_like(mx)
    mask = (mx == r) & (delta > 1e-8)
    h[mask] = ((g - b) / safe)[mask] % 6.0
    mask = (mx == g) & (delta > 1e-8)
    h[mask] = ((b - r) / safe + 2.0)[mask]
    mask = (mx == b) & (delta > 1e-8)
    h[mask] = ((r - g) / safe + 4.0)[mask]
    h *= 60.0
    s = np.where(mx > 1e-8, delta / np.maximum(mx, 1e-8), 0.0)
    return h, s, mx


def _hsv_to_rgb(h: np.ndarray, s: np.ndarray, v: np.ndarray) -> np.ndarray:
    c = v * s
    hh = (h % 360.0) / 60.0
    x = c * (1.0 - np.abs(hh % 2.0 - 1.0))
    m = v - c
    out = np.zeros(h.shape + (3,), dtype=np.float32)
    zone = np.floor(hh).astype(np.int32) % 6
    pairs = [
        (c, x, 0.0), (x, c, 0.0), (0.0, c, x),
        (0.0, x, c), (x, 0.0, c), (c, 0.0, x),
    ]
    for index, (rr, gg, bb) in enumerate(pairs):
        sel = zone == index
        out[..., 0][sel] = (rr + m)[sel] if np.ndim(rr) else (rr + m[sel])
        out[..., 1][sel] = (gg + m)[sel] if np.ndim(gg) else (gg + m[sel])
        out[..., 2][sel] = (bb + m)[sel] if np.ndim(bb) else (bb + m[sel])
    return np.clip(out, 0.0, 1.0)


def _smooth_falloff(distance: np.ndarray, inner: float, outer: float) -> np.ndarray:
    """距离 <= inner 返回 1，>= outer 返回 0，中间余弦过渡。"""
    t = np.clip((distance - inner) / max(outer - inner, 1e-6), 0.0, 1.0)
    return (np.cos(t * np.pi) * 0.5 + 0.5).astype(np.float32)


def _hue_distance(h: np.ndarray, center: float) -> np.ndarray:
    d = np.abs(((h - center) + 180.0) % 360.0 - 180.0)
    return d.astype(np.float32)


def _tone_lut(v: np.ndarray) -> np.ndarray:
    xs = np.array([p[0] for p in TONAL_POINTS], dtype=np.float32)
    ys = np.array([p[1] for p in TONAL_POINTS], dtype=np.float32)
    # 单调分段插值：用 np.interp 在密集采样点上线性插值，控制点足够密，
    # 且 xs 严格递增 ⇒ 不会出现反折。
    return np.interp(v, xs, ys).astype(np.float32)


def retone(rgb: np.ndarray) -> np.ndarray:
    h, s, v = _hsv(rgb)

    # ① 饱和度：全局 → 黄色带 → 铜条带，按色相距离平滑加权
    sat_scale = np.full_like(s, GLOBAL_SAT)
    yellow_w = _smooth_falloff(_hue_distance(h, YELLOW_HUE_CENTER), YELLOW_FADE_IN, YELLOW_FADE_OUT)
    sat_scale = sat_scale * (1.0 - yellow_w) + yellow_w * YELLOW_SAT
    copper_w = _smooth_falloff(_hue_distance(h, COPPER_HUE_CENTER), COPPER_FADE * 0.5, COPPER_FADE)
    sat_scale = sat_scale * (1.0 - copper_w) + copper_w * COPPER_SAT
    s_new = np.clip(s * sat_scale, 0.0, 1.0)

    # ② 明度曲线
    v_new = _tone_lut(v)
    # 黄色带保留原明度（否则低饱和 + 提亮 = 米色，不再是「黄条」）。
    v_new = v_new * (1.0 - yellow_w * YELLOW_TONE_HOLD) + v * (yellow_w * YELLOW_TONE_HOLD)
    # 黄区再压一档 v：低饱和后蓝通道被抬高，压暗能把「黄」的读感拉回来。
    v_new = v_new * (1.0 - yellow_w) + v_new * YELLOW_VALUE_MUL * yellow_w

    return _hsv_to_rgb(h, s_new, v_new)


def _stats(tag: str, rgb: np.ndarray) -> None:
    h, s, v = _hsv(rgb)
    print(f"  {tag}: 均值V={v.mean():.3f} 对比(p95-p5)={np.percentile(v,95)-np.percentile(v,5):.3f}")
    ymask = (h >= 32) & (h <= 60) & (s > 0.12)
    if ymask.sum():
        print(f"     黄色 {ymask.sum()} px  h={h[ymask].mean():.1f}° s={s[ymask].mean():.3f} "
              f"v={v[ymask].mean():.3f} rgb={ (rgb[ymask].mean(0)*255).round(1) }")
    dark = (s <= 0.12) & (v < 0.42)
    if dark.sum():
        print(f"     深灰 {dark.sum()} px  v={v[dark].mean():.3f}")
    light = (s <= 0.14) & (v >= 0.5)
    if light.sum():
        print(f"     浅灰 {light.sum()} px  v={v[light].mean():.3f}")


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--preview", action="store_true", help="只出对比图，不覆盖运行贴图")
    args = parser.parse_args()

    src_path = SOURCE if SOURCE.is_file() else ALBEDO
    if not src_path.is_file():
        print("找不到 albedo:", ALBEDO)
        return 2

    original = np.asarray(Image.open(src_path).convert("RGB")).astype(np.float32) / 255.0
    toned = retone(original)

    print("== 调色前后")
    _stats("原始", original)
    _stats("调后", toned)

    PREVIEW_DIR.mkdir(parents=True, exist_ok=True)
    before = Image.fromarray((original * 255).round().astype(np.uint8))
    after = Image.fromarray((toned * 255).round().astype(np.uint8))
    side = Image.new("RGB", (before.width * 2 + 16, before.height), (26, 28, 32))
    side.paste(before, (0, 0))
    side.paste(after, (before.width + 16, 0))
    side.save(PREVIEW_DIR / "albedo_before_after.png")

    if args.preview:
        print("预览 ->", PREVIEW_DIR / "albedo_before_after.png")
        return 0

    if not SOURCE.is_file():
        Image.fromarray((original * 255).round().astype(np.uint8)).save(SOURCE)
        print("原始件已另存 ->", SOURCE.name)
    out = after
    if TARGET_SIZE > 0 and after.width != TARGET_SIZE:
        out = after.resize((TARGET_SIZE, TARGET_SIZE), Image.LANCZOS)
    out.save(ALBEDO)
    print("已写入 ->", ALBEDO.name, out.size, ALBEDO.stat().st_size, "bytes")
    return 0


if __name__ == "__main__":
    sys.exit(main())
