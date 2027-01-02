# -*- coding: utf-8 -*-
"""远征00/01怪物刷新图：从各关独立设计源派生图、表与编成摘要。

正式入口为 embed_exp01_atlas_images.py（兼容原01默认用法）。本模块只读
设计源与已配准的真实顶视底图，不修改游戏数据、场景或存档。
"""
from __future__ import annotations

import argparse
from dataclasses import dataclass
import hashlib
import json
import math
import os
import re
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont, ImageOps
from workspace_paths import PROJECT_ROOT as ROOT, work_path

# 两关共享正式静态房图，但关卡数据、成品网页与附件目录独立。
# 只登记已经核实的关卡；不把其他房型/变体默认映射到远征01。
SUPPORTED_LEVELS = ("expedition_00", "expedition_01")
DEFAULT_LEVEL = "expedition_01"


@dataclass(frozen=True)
class AtlasTarget:
    level_id: str
    layout_level_id: str

    @property
    def number(self):
        return self.level_id.rsplit("_", 1)[1]

    @property
    def doc_dir(self):
        return ROOT / "docs/v0.1/design/refs" / ("expedition" + self.number)

    @property
    def title(self):
        return "远征关卡" + self.number + "怪物刷新图"

    @property
    def page(self):
        return self.doc_dir / (self.title + ".html")

    @property
    def directory(self):
        return self.doc_dir / "spawn_atlas/floor_00"

    @property
    def floor(self):
        return ROOT / "art_source/design/whitebox/tower_zones" / self.level_id / "v001/data/floors/floor_00.json"

    @property
    def runtime_floor(self):
        return ROOT / "data/level_plans" / self.level_id / "floors/floor_00.json"

    @property
    def room_root(self):
        return ROOT / "assets/art/environments/tower_zones/expedition/runtime/room_instances" / self.layout_level_id


def target_for(level_id=DEFAULT_LEVEL):
    if level_id not in SUPPORTED_LEVELS:
        raise ValueError(f"尚未登记本图鉴的关卡: {level_id}")
    return AtlasTarget(level_id, "expedition_01")


# 兼容已有01只读辅助调用；新调用应显式按目标关卡取路径。
_DEFAULT = target_for()
DOC_DIR, PAGE, ATLAS_DIR = _DEFAULT.doc_dir, _DEFAULT.page, _DEFAULT.directory
FLOOR, RUNTIME_FLOOR = _DEFAULT.floor, _DEFAULT.runtime_floor
ROOM_ROOT = _DEFAULT.room_root
BOXDIR = ROOT / "data/spawn_boxes"
CAPTURE_MANIFEST = "capture_manifest.json"
SUMMARY = "spawn_summary.json"
FONT_PATHS = ["C:/Windows/Fonts/msyhbd.ttc", "C:/Windows/Fonts/msyh.ttc", "C:/Windows/Fonts/simhei.ttf"]
ROOM_NAMES = {
    "entry": "入口安全屋", "room_01": "数据连廊01", "room_02": "数据库房间01",
    "room_03": "办公室01", "room_04": "U形走廊", "room_05": "通道桥",
    "room_06": "数据库房间02", "room_07": "标准房间", "room_08": "L形走廊",
    "room_09": "事件房", "room_10": "终端前厅", "boss": "首领·深井竞技场",
    "extraction": "撤离屋",
}
MONSTER_NAMES = {
    "melee_chaser": "小僵尸", "melee_chaser_strong": "强化小僵尸",
    "ranged_caster": "警察僵尸", "ranged_caster_strong": "强化警察",
    "fat_zombie03": "胖子僵尸", "fat_zombie03_strong": "强化胖子",
    "exploder": "炸弹果", "exploder_strong": "强化炸弹果",
    "ambusher": "伏击者", "summoner": "召唤者", "elite": "精英", "boss": "首领",
    "strong_random": "随机强化", "ambush": "伏击编成（请求类型）",
    "crt_lasher": "甩线怪", "crt_shooter": "黄眼射手", "crt_orb": "滚屏球怪",
    "interferer_a": "干扰者 A", "interferer_b": "干扰者 B", "interferer_c": "干扰者 C",
    "interferer_pool": "干扰者 A/B/C（三选一）",
}
INTERFERER_POOL = frozenset(("interferer_a", "interferer_b", "interferer_c"))
KIND = {
    "melee_chaser": "#e53935", "melee_chaser_strong": "#ef7a72",
    "ranged_caster": "#1565c0", "ranged_caster_strong": "#4a8fe0",
    "fat_zombie03": "#ef6c00", "fat_zombie03_strong": "#f9a825",
    "exploder": "#b8952a", "exploder_strong": "#c9a227",
    "ambusher": "#7b1fa2", "summoner": "#8e24aa", "elite": "#8e24aa", "boss": "#c62828",
    "crt_lasher": "#e53935", "crt_shooter": "#1976d2", "crt_orb": "#ef6c00",
    "interferer_a": "#9b59c8", "interferer_b": "#9b59c8", "interferer_c": "#9b59c8",
    "interferer_pool": "#9b59c8",
}


def part_kind(part):
    """Pool entries are one declared group, not one entry per possible member."""
    if frozenset(part.get("type_pool", [])) == INTERFERER_POOL:
        return "interferer_pool"
    return part["t"]


def part_name(part):
    kind = part_kind(part)
    if kind == "interferer_pool":
        return MONSTER_NAMES[kind]
    if part.get("type_pool"):
        return " / ".join(MONSTER_NAMES.get(t, t) for t in part["type_pool"]) + "（随机任选）"
    return MONSTER_NAMES.get(kind, kind)


def read_json(path):
    return json.loads(Path(path).read_text(encoding="utf-8-sig"))


def write_json(path, data):
    Path(path).write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def sha256(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def json_digest(data):
    return hashlib.sha256(json.dumps(data, sort_keys=True, ensure_ascii=False).encode("utf-8")).hexdigest()


def load_floor(level_id=DEFAULT_LEVEL):
    """本图只检查自己消费的楼层；不自动同步或覆盖其他并行任务的数据。"""
    target = target_for(level_id)
    raw = target.floor.read_bytes()
    if raw != target.runtime_floor.read_bytes():
        raise ValueError(f"远征{target.number} floor_00 设计源与运行投影不一致，先核对同步，不生成新图")
    digest = hashlib.sha256(raw).hexdigest()
    manifest = read_json(ROOT / "data/runtime_design_data_manifest.json")
    entries = [x for x in manifest["files"] if x["runtime"] == target.runtime_floor.relative_to(ROOT).as_posix()]
    if len(entries) != 1 or entries[0]["sha256"] != digest or entries[0]["source"] != target.floor.relative_to(ROOT).as_posix():
        raise ValueError(f"远征{target.number} floor_00 投影清单哈希不一致")
    floor = json.loads(raw)
    keys = [r["key"] for r in floor["rooms"]]
    expected = ["entry", *floor["main_path"], "boss", "extraction"]
    if floor.get("level_id") != level_id or int(floor["floor_index"]) != 0 or keys != expected or len(set(keys)) != len(keys):
        raise ValueError("关卡/楼层身份或主路房号顺序不符；请先扩展当前工具的范围")
    return floor


def geometry_digest(floor):
    fields = ("key", "size_m", "template_id", "template_variant", "template_rotation_deg", "connection_ports")
    return json_digest([{k: room.get(k) for k in fields} for room in floor["rooms"]])


def scene_path(key, level_id=DEFAULT_LEVEL):
    # Boss底图取共享深井结构本体；二阶段控制器的绑定壳单独登记，
    # 不把动态武装、演出位置当成普通刷怪盒。
    name = {"entry": "start", "boss": "boss_room_02"}.get(key, key)
    return target_for(level_id).room_root / f"f00_{name}_static_layout.tscn"


def scene_hashes(floor):
    """只跟踪正式场景及文本场景/资源直接递归引用，不扫描无关资产。"""
    pending = [scene_path(room["key"], floor["level_id"]) for room in floor["rooms"]]
    target = target_for(floor["level_id"])
    plan = target.floor.parent.parent / "level_plan.json"
    if read_json(plan).get("furnishing", {}).get("reactive_vault"):
        if plan.read_bytes() != (target.runtime_floor.parent.parent / plan.name).read_bytes():
            raise ValueError("设施装配的关卡计划与运行投影不一致，停止出图")
        pending.extend((plan, ROOT / "src/world3d/ReactiveVaultProp3D.gd",
                        ROOT / "src/world3d/ReactivePropParts3D.gd"))
    result = {}
    while pending:
        path = pending.pop().resolve()
        key = path.relative_to(ROOT).as_posix()
        if key in result:
            continue
        if not path.is_file():
            raise ValueError(f"底图资源缺失: {key}")
        raw = path.read_bytes()
        if path.suffix in (".tscn", ".tres", ".gd", ".gdshader", ".import", ".json"):
            raw = raw.replace(b"\r\n", b"\n")
        result[key] = hashlib.sha256(raw).hexdigest()
        if path.suffix in (".tscn", ".tres"):
            for value in re.findall(r'(?m)^\[ext_resource [^\n]*?path="res://([^"\n]+)"', raw.decode("utf-8-sig")):
                pending.append(ROOT / value)
        sidecar = path.with_name(path.name + ".import")
        if sidecar.is_file():
            result[sidecar.relative_to(ROOT).as_posix()] = hashlib.sha256(sidecar.read_bytes().replace(b"\r\n", b"\n")).hexdigest()
    return dict(sorted(result.items()))


def load_boxes(floor):
    ids = {p["box"] for r in floor["rooms"] for p in r.get("spawn_placements", [])}
    result = {}
    for box_id in sorted(ids):
        raw = read_json(BOXDIR / f"{box_id}.json")
        if raw["box_id"] != box_id:
            raise ValueError(f"刷怪盒ID不匹配: {box_id}")
        result[box_id] = raw
    return result


def count_bound(value):
    lo, hi = (value["min"], value["max"]) if isinstance(value, dict) else (value, value)
    if any(isinstance(n, bool) or not isinstance(n, (int, float)) or not math.isfinite(n) or int(n) != n for n in (lo, hi)) or lo <= 0 or hi < lo:
        raise ValueError(f"无效编成数量: {value}")
    return int(lo), int(hi)


def spawn_parts(raw, multiplier=1, bonus=0):
    """显示声明的有效数量区间：与运行时先乘后加、身份条目不参与的口径一致。"""
    if not isinstance(raw, list) or not raw:
        raise ValueError("编成清单缺失或为空")
    out = []
    for entry in raw:
        kind = str(entry.get("type", ""))
        pool = entry.get("type_pool", [])
        if not kind:
            if not pool or any(t in ("elite", "boss") for t in pool):
                raise ValueError(f"不支持的怪种声明: {entry}")
            kind = " / ".join(str(t) for t in pool)
        lo, hi = count_bound(entry["count"])
        if kind not in ("elite", "boss"):
            lo, hi = lo * multiplier + bonus, hi * multiplier + bonus
            bonus = 0
        row = {"t": kind, "n": lo, "hi": hi if hi > lo else None}
        if pool:
            row["type_pool"] = pool
        for field in ("delay_sec", "min_player_distance_m", "spawn_vfx_asset_id", "crt_start_powered"):
            if field in entry:
                row[field] = entry[field]
        out.append(row)
    if bonus:
        raise ValueError("count_bonus 未能应用于普通条目")
    return out


def box_parts(placement, boxes):
    raw = placement["spawn_overrides"] if "spawn_overrides" in placement else boxes[placement["box"]]["spawns"]
    multiplier = int(placement.get("count_multiplier", 1))
    bonus = int(placement.get("count_bonus", 0))
    if multiplier < 1 or bonus < 0:
        raise ValueError(f"无效盒数量覆盖: {placement}")
    return spawn_parts(raw, multiplier, bonus)


def box_size(placement, boxes):
    if "size_m" in placement:
        w, d = placement["size_m"]
    else:
        w, _, d = boxes[placement["box"]]["size_m"]
    return [float(w), float(d)]


def total_bounds(parts):
    return [sum(p["n"] for p in parts), sum(p["hi"] if p["hi"] is not None else p["n"] for p in parts)]


def bounds_text(bounds):
    lo, hi = bounds
    return f"{lo}–{hi}" if hi > lo else str(lo)


def fmt(value):
    return f"{float(value):g}"


def xy(value):
    return [float(value[0]), float(value[1])]


def inward(port):
    vx, vz = xy(port["outward"])
    length = math.hypot(vx, vz)
    if not length:
        raise ValueError("端口外法线为空")
    return [-vx / length, -vz / length]


def side_label(direction):
    x, z = direction
    return ("东半区" if x > 0 else "西半区") if abs(x) >= abs(z) else ("南半区" if z > 0 else "北半区")


def door_width(port):
    return float(port.get("door_width_m", 0.0) or 2.2)


def collect_trigger(room):
    enc = room.get("encounter", {})
    raw = enc.get("trigger")
    if not raw:
        return None
    entries = raw if isinstance(raw, list) else [raw]
    ports = {p["port_id"]: p for p in room.get("connection_ports", [])}
    opposite = enc.get("remote_spawn_policy") == "opposite_entry"
    zones = []
    for i, entry in enumerate(entries, 1):
        if not isinstance(entry, dict) or not entry:
            raise ValueError(f"{room['key']} 触发区{i}无效")
        shape = entry.get("shape", "circle")
        zone = {"i": i, "shape": shape, "regions": []}
        origin = entry.get("origin_port_id") or enc.get("spawn_origin_port_id", "")
        if shape == "door_entries":
            zone.update(port_ids=entry["port_ids"], inset=float(entry.get("inset_m", 0)), depth=float(entry.get("depth_m", 1)))
            if not zone["port_ids"]:
                raise ValueError(f"{room['key']} 门内侧触发无端口")
            for pid in zone["port_ids"]:
                port = ports[pid]
                ix, iz = inward(port)
                x, z = xy(port["position_m"])
                depth, width = zone["depth"], door_width(port)
                shift = zone["inset"] + depth / 2
                region = {"label": f"{i}-{pid}", "shape": "box", "center": [x + ix * shift, z + iz * shift],
                          "size": [depth, width] if abs(ix) > 0.5 else [width, depth], "origin_port": pid}
                zone["regions"].append(region)
        else:
            region = {"label": str(i), "shape": shape, "origin_port": origin}
            if shape == "box":
                region.update(center=xy(entry["center_m"]), size=xy(entry["size_m"]))
                zone.update(center=region["center"], size=region["size"])
            elif shape == "circle":
                region.update(center=xy(entry.get("offset_m", [0, 0])), radius=float(entry.get("radius_m", 6)))
                zone.update(offset=region["center"], radius=region["radius"])
            elif shape == "band":
                axis = entry["axis"]
                if axis not in ("x", "z"):
                    raise ValueError(f"{room['key']} 触发带轴无效")
                w, h = xy(room["size_m"])
                t = float(entry["thickness_m"])
                region.update(shape="box", center=xy(entry.get("offset_m", [0, 0])), size=[w, t] if axis == "x" else [t, h])
                zone.update(axis=axis, thickness=t, offset=region["center"])
            else:
                raise ValueError(f"{room['key']} 不支持的触发区形状: {shape}")
            zone["regions"].append(region)
        for region in zone["regions"]:
            pid = region["origin_port"]
            if pid and pid not in ports:
                raise ValueError(f"{room['key']} 触发区引用不存在的端口 {pid}")
            if opposite:
                if not pid:
                    raise ValueError(f"{room['key']} 触发区未指定必要入口")
                region["direction"] = inward(ports[pid])
                region["spawn_side"] = side_label(region["direction"])
        zones.append(zone)
    return {"zones": zones, "opposite_entry": opposite}


def room_summary(room, boxes, strong):
    key = room["key"]
    enc = room.get("encounter", {})
    trigger = collect_trigger(room)
    reinforce = room.get("boss_reinforcement_plan", {})
    mode = "boss" if room.get("room_type") == "BOSS_ROOM" else (
        "timed" if trigger else ("preplaced" if enc.get("spawn_mode") == "preplaced" else ("boxes" if room.get("spawn_placements") else "none")))
    placements = []
    for i, p in enumerate(room.get("spawn_placements", [])):
        if "anchor_node" in p:
            raise ValueError(f"{key} 盒{i} 使用场景锚点，须另行取得真实坐标，不能猜测")
        parts = box_parts(p, boxes)
        for part in parts:
            part["effective_delay_sec"] = 0.0 if mode == "preplaced" else float(p.get("delay_sec", 0)) + float(part.get("delay_sec", 0))
        placements.append({"i": i, "box_id": p["box"], "c": xy(p["center_m"]), "s": box_size(p, boxes),
                           "rotation_deg": float(p.get("rotation_deg", 0)),
                           "over": any(k in p for k in ("spawn_overrides", "size_m", "count_bonus", "count_multiplier")),
                           "count_bonus": int(p.get("count_bonus", 0)), "count_multiplier": int(p.get("count_multiplier", 1)),
                           "parts": parts, "total": total_bounds(parts)})
    stages = []
    used = []
    for index, stage in enumerate(enc.get("stages", []), 1):
        if "boxes" in stage:
            indices = stage["boxes"]
            if any(i < 0 or i >= len(placements) for i in indices):
                raise ValueError(f"{key} 波次盒索引出界")
            used.extend(indices)
            parts = [p for i in indices for p in placements[i]["parts"]]
            stages.append({"i": index, "boxes": indices, "parts": parts, "total": total_bounds(parts)})
        elif "monsters" in stage:
            parts = spawn_parts(stage["monsters"])
            stages.append({"i": index, "parts": parts, "total": total_bounds(parts)})
        else:
            raise ValueError(f"{key} 不支持的波次编成格式")
    if placements and sorted(used) != list(range(len(placements))):
        raise ValueError(f"{key} 预定盒未恰好引用一次")
    if mode == "preplaced" and len(stages) != 1:
        raise ValueError(f"{key} 预置房不只一批")
    if mode == "none" and (enc or placements or room.get("enemy_spawn_plan")):
        raise ValueError(f"{key} 编成未被当前图鉴工具识别")
    settings = {k: v for k, v in enc.items() if k not in ("trigger", "stages")}
    return {
        "key": key, "name": ROOM_NAMES.get(key, key), "room_id": room.get("room_id", key),
        "content_type": room.get("content_type") or room.get("room_type"), "mode": mode,
        "template_id": room["template_id"], "template_variant": room.get("template_variant", ""),
        "size_m": xy(room["size_m"]), "ports": room.get("connection_ports", []),
        "boxes": placements, "stages": stages, "trigger": trigger, "encounter": settings,
        "boss_reinforcement": reinforce,
        "strong_variant": {"enabled": bool(strong.get("enabled")), "chance": strong.get("chance", 0),
                           "suppressed": key in strong.get("suppressed_rooms", [])},
        "topdown": f"{key}_topdown.png", "image": f"{key}_spawn.jpg",
    }


VARIANT_SCRIPT = ROOT / "src/enemy3d/MonsterVariants.gd"


def variant_multipliers():
    """从 `MonsterVariants.gd` 读「强化怪 → 原怪」的倍率，不在 Python 里另抄一份。

    强化怪在运行时由 `MonsterInjector._stat_override` 从原怪**实时派生**，
    关卡 `monster_rules` 里**故意不写**强化怪行（写了两份真源就会互相漂）。
    图鉴需要显示具体数值，因此在这里按同一份倍率现场算；解析失败直接报错，
    不允许静默退回 1.0 把「显示 198 血」当成「强化后还是 198」。
    """
    text = VARIANT_SCRIPT.read_text(encoding="utf-8-sig")
    hp_const = re.search(r"(?m)^const STRONG_HP_MULTIPLIER := ([\d.]+)\s*$", text)
    block = re.search(r"(?ms)^const VARIANTS := \{\n(.*?)^\}", text)
    if hp_const is None or block is None:
        raise ValueError("强化怪倍率表已改结构，图鉴无法派生强化怪属性")
    hp_default = float(hp_const.group(1))
    # `variant_id` 可能写成字符串字面量，也可能引用同文件的常量（如 `EXPLODER_STRONG`）。
    constants = {
        name: value
        for name, value in re.findall(r'(?m)^const ([A-Z][A-Z0-9_]+) := "([^"]*)"\s*$', text)
    }
    table = {}
    for match in re.finditer(r'(?m)^\t"([a-z0-9_]+)": \{(.*?)^\t\},', block.group(1), re.S):
        base, body = match.group(1), match.group(2)
        variant = re.search(r'"variant_id": ("([a-z0-9_]+)"|([A-Z][A-Z0-9_]+))', body)
        hp = re.search(r'"hp_mult": (STRONG_HP_MULTIPLIER|[\d.]+)', body)
        damage = re.search(r'"damage_mult": ([\d.]+)', body)
        if variant is None or hp is None:
            raise ValueError(f"强化怪 {base} 的倍率声明无法解析")
        variant_id = variant.group(2) or constants.get(variant.group(3) or "", "")
        if not variant_id:
            raise ValueError(f"强化怪 {base} 的 variant_id 常量无法解析")
        table[variant_id] = (
            base,
            hp_default if hp.group(1) == "STRONG_HP_MULTIPLIER" else float(hp.group(1)),
            float(damage.group(1)) if damage else 1.0,
        )
    if not table:
        raise ValueError("强化怪倍率表为空")
    return table


def resolve_stats(rules, used_kinds):
    """逐怪种给出图鉴要显示的数值行；强化怪按原怪 × 倍率现场派生。"""
    per_kind = rules["stats"]["per_kind"]
    multipliers = variant_multipliers()
    rows, derived = {}, {}
    for kind in sorted(used_kinds):
        if kind in per_kind:
            rows[kind] = per_kind[kind]
            continue
        if kind not in multipliers:
            raise ValueError(f"图鉴所用怪物 {kind} 既无属性行也不是可派生的强化怪")
        base, hp_mult, damage_mult = multipliers[kind]
        base_row = per_kind.get(base)
        if base_row is None:
            raise ValueError(f"强化怪 {kind} 的原怪 {base} 缺少属性行")
        row = dict(base_row)
        if "hp" in base_row:
            row["hp"] = int(round(float(base_row["hp"]) * hp_mult))
        if "damage" in base_row:
            row["damage"] = int(round(float(base_row["damage"]) * damage_mult))
        rows[kind] = row
        derived[kind] = base
    return rows, derived


def collect_exp00_context(floor, rooms, source_level, runtime_level):
    """00专属图表资料：显式CRT编成、关卡开关与共享首领二阶段。

    只派生数据；不抽游戏随机池，不执行遭遇，不把武装平台部件算作刷怪盒。
    """
    target = target_for(floor["level_id"])
    raw_rules = source_level["monster_rules"]
    rule_projection = runtime_level["monster_rules"]
    used_kinds = {kind for r in rooms for s in r["stages"] for p in s["parts"]
                  for kind in (p.get("type_pool") or [p["t"]])}
    stats, derived = resolve_stats(raw_rules, used_kinds)
    projected, _ = resolve_stats(rule_projection, used_kinds)
    if stats != projected:
        raise ValueError("远征00 图鉴所用怪物属性存在设计源/运行投影漂移")
    entry_scene = ROOT / "scenes/ExpeditionLevel00_3D.tscn"
    text = entry_scene.read_text(encoding="utf-8-sig")
    fields = ("expedition_run_id", "run_seed_override", "require_entry_reachable_spawns",
              "expedition_non_boss_combat_enabled", "expedition_secret_combat_enabled",
              "expedition_extraction_defense_enabled", "room_ceiling_light_only", "main_story_profile")
    flags = {}
    for field in fields:
        match = re.search(r"(?m)^" + re.escape(field) + r"\s*=\s*(.+)$", text)
        if match is None:
            raise ValueError(f"远征00 正式场景未声明图鉴所用字段: {field}")
        flags[field] = json.loads(match.group(1).strip())
    if flags["expedition_run_id"] != target.level_id or not flags["expedition_non_boss_combat_enabled"]:
        raise ValueError("远征00 正式运行身份或普通房编成开关已变，需要核对图鉴范围")
    source_mimic = source_level.get("clear_drops", {}).get("room_overrides", {})
    runtime_mimic = runtime_level.get("clear_drops", {}).get("room_overrides", {})
    mimic = {r["key"]: source_mimic.get(r["key"], {}).get("mimic_chance")
             for r in rooms if r["key"] in floor["main_path"]}
    if mimic != {key: runtime_mimic.get(key, {}).get("mimic_chance") for key in mimic}:
        raise ValueError("远征00 图鉴所用房间拟态规则存在设计源/运行投影漂移")
    # 正式Boss绑定壳另含动态武装平台；底图仍使用已配准的共享深井结构。
    wrapper = target.room_root / "f00_boss_static_layout.tscn"
    wrapper_text = wrapper.read_text(encoding="utf-8-sig")
    if '[node name="PlatformSentinelEncounter" type="Node3D" parent="."]' not in wrapper_text:
        raise ValueError("Boss正式绑定壳未找到武装平台遭遇")
    unit = ROOT / "src/enemy3d/PlatformSentinelUnit3D.gd"
    hp_match = re.search(r"(?m)^const ARM_HP := (\d+)\s*$", unit.read_text(encoding="utf-8-sig"))
    if hp_match is None:
        raise ValueError("武装平台生命值声明已变，须重新核对二阶段摘要")
    arms = len(re.findall(r'(?m)^\[node name="[^"]+" parent="PlatformSentinelEncounter/Arms" instance=', wrapper_text))
    sentries = len(re.findall(r'(?m)^\[node name="[^"]+" parent="PlatformSentinelEncounter/Sentries" instance=', wrapper_text))
    if arms <= 0 or sentries <= 0:
        raise ValueError("武装平台绑定壳缺少正式部件")
    boss = next(r for r in floor["rooms"] if r["key"] == "boss")
    return {
        "layout_level_id": target.layout_level_id,
        "entry_scene": entry_scene.relative_to(ROOT).as_posix(),
        "scene_flags": flags,
        "monster_rules_source": (target.floor.parent.parent / "level_plan.json").relative_to(ROOT).as_posix(),
        "monster_stats": stats,
        "monster_stats_derived_from": derived,
        "mimic_chance_by_room": mimic,
        "boss_phases": {"initial_content_id": boss["boss_content_id"], "initial_hp": stats["boss"]["hp"],
                        "platform_content_id": "boss_exp01_platform_sentinel", "arm_count": arms,
                        "arm_hp": int(hp_match.group(1)), "sentry_count": sentries,
                        "scene": wrapper.relative_to(ROOT).as_posix(),
                        "scene_sha256": sha256(wrapper), "arm_hp_source": unit.relative_to(ROOT).as_posix()},
    }


def make_summary(floor, capture, image_dir=None):
    target = target_for(floor["level_id"])
    source_level = read_json(target.floor.parent.parent / "level_plan.json")
    runtime_level = read_json(target.runtime_floor.parent.parent / "level_plan.json")
    strong = source_level.get("monster_rules", {}).get("strong_variant", {})
    if strong != runtime_level.get("monster_rules", {}).get("strong_variant", {}):
        raise ValueError("图鉴使用的强化概率规则存在源/投影漂移")
    boxes = load_boxes(floor)
    rooms = [room_summary(r, boxes, strong) for r in floor["rooms"]]
    for room in rooms:
        if image_dir is not None:
            room["image_sha256"] = sha256(Path(image_dir) / room["image"])
    result = {"schema": "shellstorm2.design.spawn_atlas.v1", "level_id": floor["level_id"], "floor_index": floor["floor_index"],
              "coordinate_frame": "L2_author_x_right_z_down", "scope": "main_route_static_room_art_and_declared_encounters",
              "floor_source": target.floor.relative_to(ROOT).as_posix(), "floor_sha256": sha256(target.floor),
              "box_sha256": {key: sha256(BOXDIR / f"{key}.json") for key in boxes},
              "capture_manifest_digest": json_digest(capture), "rooms": rooms}
    if target.level_id == "expedition_00":
        result["level_context"] = collect_exp00_context(floor, rooms, source_level, runtime_level)
    return result


def font(px):
    for path in FONT_PATHS:
        if os.path.isfile(path):
            return ImageFont.truetype(path, px)
    raise ValueError("缺少可用中文字体，不能生成乱码标注")


def rgb(code):
    return tuple(int(code[i:i + 2], 16) for i in (1, 3, 5))


def overlap(a, b):
    return a[0] < b[2] and a[2] > b[0] and a[1] < b[3] and a[3] > b[1]


class Canvas:
    """相机投影唯一出口；所有标注在缩放/裁切前绘制于同一像素平面。"""
    def __init__(self, image, report):
        self.im = image
        self.w, self.h = image.size
        self.ox, self.oz = report["world_center_m"]
        self.ppm = self.h / float(report["ortho_span_m"])
        self.draw = ImageDraw.Draw(image, "RGBA")
        self.sw = max(2, round(self.ppm * 0.18))
        self.labels = []
        vis = ImageOps.grayscale(image).point(lambda v: 255 if v > 20 else 0).getbbox()
        if vis is None:
            raise ValueError(f"{report['room']} 底图无可见内容")
        self.extents = [vis]

    def point(self, x, z):
        return (self.w / 2 + (x - self.ox) * self.ppm, self.h / 2 + (z - self.oz) * self.ppm)

    def mark(self, coords):
        self.extents.append(tuple(coords))

    def polygon(self, points, color, dashed=False, fill_alpha=0):
        pixels = [self.point(*p) for p in points]
        self.mark((min(p[0] for p in pixels), min(p[1] for p in pixels), max(p[0] for p in pixels), max(p[1] for p in pixels)))
        if fill_alpha:
            self.draw.polygon(pixels, fill=(*color, fill_alpha))
        closed = pixels + pixels[:1]
        for a, b in zip(closed, closed[1:]):
            if not dashed:
                self.draw.line([a, b], fill=color, width=self.sw + 1)
                continue
            length = max(1.0, math.dist(a, b))
            for k in range(0, math.ceil(length), 20):
                lo, hi = k / length, min(1.0, (k + 10) / length)
                self.draw.line([(a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t) for t in (lo, hi)], fill=color, width=self.sw + 1)

    def rectangle(self, center, size, color, dashed=False, fill_alpha=0, rotation=0):
        w, h = size
        a = math.radians(rotation)
        cx, cz = center
        polygon = [(cx + x * math.cos(a) - z * math.sin(a), cz + x * math.sin(a) + z * math.cos(a))
                   for x, z in [(-w / 2, -h / 2), (w / 2, -h / 2), (w / 2, h / 2), (-w / 2, h / 2)]]
        self.polygon(polygon, color, dashed, fill_alpha)

    def circle(self, center, radius, color, fill_alpha=0):
        x, y = self.point(*center)
        r = radius * self.ppm
        box = (x - r, y - r, x + r, y + r)
        self.mark(box)
        self.draw.ellipse(box, fill=(*color, fill_alpha) if fill_alpha else None, outline=color, width=self.sw)

    def badge(self, text, center_px, color, size=23, avoid=True):
        f = font(size)
        left, top, right, bottom = self.draw.textbbox((0, 0), text, font=f)
        bw, bh = right - left + 16, bottom - top + 12
        x, y = center_px
        candidates = [(x, y), (x, y - bh - 5), (x, y + bh + 5), (x, y - 2 * bh - 10), (x, y + 2 * bh + 10)]
        chosen = None
        for cx, cy in candidates:
            cx = min(self.w - bw / 2 - 4, max(bw / 2 + 4, cx))
            cy = min(self.h - bh / 2 - 4, max(bh / 2 + 4, cy))
            rect = (cx - bw / 2, cy - bh / 2, cx + bw / 2, cy + bh / 2)
            if not avoid or not any(overlap(rect, other) for other in self.labels):
                chosen = rect
                break
        if chosen is None:
            raise ValueError(f"标注重叠，需扩大图像布局: {text}")
        self.labels.append(chosen)
        self.mark(chosen)
        self.draw.rounded_rectangle(chosen, radius=5, fill=(255, 255, 255, 244), outline=color, width=2)
        self.draw.text((chosen[0] + 8 - left, chosen[1] + 6 - top), text, font=f, fill=color)
        return chosen

    def arrow(self, start, end, color):
        a, b = self.point(*start), self.point(*end)
        length = math.dist(a, b)
        if length < 2:
            return
        ux, uy = (b[0] - a[0]) / length, (b[1] - a[1]) / length
        head = min(length * 0.4, 13)
        for k in range(0, max(0, int(length - head)), 16):
            e = min(length - head, k + 8)
            self.draw.line([(a[0] + ux * k, a[1] + uy * k), (a[0] + ux * e, a[1] + uy * e)], fill=color, width=self.sw)
        p = (b[0] - ux * head, b[1] - uy * head)
        self.draw.polygon([b, (p[0] - uy * head * 0.4, p[1] + ux * head * 0.4), (p[0] + uy * head * 0.4, p[1] - ux * head * 0.4)], fill=color)

    def finish(self, room_size):
        w, h = room_size
        margin = min(7.5, max(3.2, max(w, h) * 0.13))
        x0, y0 = self.point(-w / 2 - margin, -h / 2 - margin)
        x1, y1 = self.point(w / 2 + margin, h / 2 + margin)
        pad = 12
        ext = self.extents
        if any(a[0] < 0 or a[1] < 0 or a[2] > self.w or a[3] > self.h for a in ext):
            raise ValueError("标注超出原始相机画框，需扩大取景")
        crop = (max(0, math.floor(min(x0, min(a[0] for a in ext) - pad))),
                max(0, math.floor(min(y0, min(a[1] for a in ext) - pad))),
                min(self.w, math.ceil(max(x1, max(a[2] for a in ext) + pad))),
                min(self.h, math.ceil(max(y1, max(a[3] for a in ext) + pad))))
        im = self.im.crop(crop)
        if min(im.size) > 1100:
            scale = 1100 / min(im.size)
            im = im.resize((round(im.width * scale), round(im.height * scale)), Image.Resampling.LANCZOS)
        return im


def draw_room(room, report, source_dir, out_dir):
    with Image.open(Path(source_dir) / room["topdown"]) as photo:
        c = Canvas(photo.convert("RGB"), report)
    orange = (198, 96, 0)
    if room["trigger"]:
        for zone in room["trigger"]["zones"]:
            for r in zone["regions"]:
                x, z = r["center"]
                if r["shape"] == "circle":
                    depth = 2 * r["radius"]
                    c.circle(r["center"], r["radius"], (255, 138, 0), 80)
                    dims = f"R{fmt(r['radius'])}m"
                else:
                    w, depth = r["size"]
                    c.rectangle(r["center"], r["size"], (255, 138, 0), fill_alpha=84)
                    dims = f"{fmt(w)}×{fmt(depth)}m"
                title = f"触发{r['label']} · {dims}" + (f" · {r['origin_port']}" if r["origin_port"] else "")
                px, py = c.point(x, z - depth / 2)
                c.badge(title, (px, py - 17), orange, 21)
                if "direction" in r:
                    dx, dz = r["direction"]
                    span_x, span_z = r.get("size", [depth, depth])
                    c.arrow((x - dx * span_x * 0.18, z - dz * span_z * 0.18),
                            (x + dx * span_x * 0.24, z + dz * span_z * 0.24), orange)
                    px, py = c.point(x, z)
                    c.badge(f"{r['label']} → {r['spawn_side']}", (px, py + 22), orange, 19)
    reinforce = room["boss_reinforcement"]
    if reinforce.get("enabled"):
        points = [(row["x_m"], z) for row in reinforce.get("spawn_rows", []) for z in row["z_m"]]
        for point in points:
            c.circle(point, 0.85, (190, 45, 45), 235)
        if points:
            px, py = c.point(sum(p[0] for p in points) / len(points), max(p[1] for p in points))
            c.badge(f"增援标记 · {len(points)} 点", (px, py + 47), (160, 25, 25), 22)
    for b in room["boxes"]:
        color = rgb(KIND.get(part_kind(b["parts"][0]), "#dc3545"))
        c.rectangle(b["c"], b["s"], color, b["over"], 25, b["rotation_deg"])
        c.badge(f"#{b['i']} ×{bounds_text(b['total'])}", c.point(*b["c"]), color, 24)
    for p in room["ports"]:
        px, pz = xy(p["position_m"])
        ix, iz = inward(p)
        ox, oz = -ix, -iz
        color = (0, 164, 224) if p.get("target") else (91, 109, 128)
        half = door_width(p) / 2
        a, b = c.point(px - oz * half, pz + ox * half), c.point(px + oz * half, pz - ox * half)
        c.draw.line([a, b], fill=color, width=max(4, round(c.ppm * 0.5)))
        end = (px + ox * 4.6, pz + oz * 4.6)
        c.draw.line([c.point(px, pz), c.point(*end)], fill=color, width=c.sw)
        c.circle(end, 0.7, color, 255)
        target = p.get("target", "")
        text = p["port_id"] + (" → " + target.replace("room_", "r") if target else "")
        lx, ly = c.point(px + ox * 5.1, pz + oz * 5.1)
        c.badge(text, (lx, ly - 25 if abs(ox) > 0.5 else ly + 26 * oz), (7, 84, 112) if target else (70, 84, 98), 21)
    out = Path(out_dir) / room["image"]
    c.finish(room["size_m"]).save(out, quality=87, optimize=True)
    return out


def validate_capture(floor, capture, source_dir, dependencies=None):
    if capture.get("schema") != "shellstorm2.design.spawn_capture.v1" or capture.get("level_id") != floor["level_id"] or capture.get("floor_index") != floor["floor_index"]:
        raise ValueError("底图清单的关卡/楼层身份不匹配")
    if capture.get("coordinate_frame") != "L2_author_x_right_z_down" or capture.get("geometry_sha256") != geometry_digest(floor):
        raise ValueError("房间尺寸或端口等几何声明已变，须重新捕获底图")
    if capture.get("scene_dependencies") != (scene_hashes(floor) if dependencies is None else dependencies):
        raise ValueError("底图相关场景或资源已变，须重新捕获底图")
    if "reuse" in capture:
        reuse = capture["reuse"]
        target = target_for(floor["level_id"])
        if (target.level_id == target.layout_level_id
                or reuse.get("from_level_id") != target.layout_level_id
                or reuse.get("geometry_sha256") != capture["geometry_sha256"]
                or reuse.get("captured_at") != capture["captured_at"]
                or not reuse.get("source_manifest_digest")):
            raise ValueError("共享底图的来源登记无效")
    rows = capture["rooms"]
    if [r["room"] for r in rows] != [r["key"] for r in floor["rooms"]]:
        raise ValueError("底图房间覆盖/顺序不一致")
    for row, room in zip(rows, floor["rooms"]):
        key = room["key"]
        path = Path(source_dir) / f"{key}_topdown.png"
        expected_scene = "res://" + scene_path(key, floor["level_id"]).relative_to(ROOT).as_posix()
        if not row.get("ok") or row["file"] != path.name or row["scene"] != expected_scene or xy(row["world_size_m"]) != xy(room["size_m"]):
            raise ValueError(f"{key} 底图来源、尺寸或捕获状态不符")
        if row["alignment"]["ports_matched"] != len(room["connection_ports"]) or float(row["alignment"]["max_port_error_m"]) > 0.35:
            raise ValueError(f"{key} 端口配准未通过")
        if not math.isfinite(float(row["ortho_span_m"])) or float(row["ortho_span_m"]) <= 0:
            raise ValueError(f"{key} 相机参数无效")
        with Image.open(path) as im:
            if list(im.size) != row["px"] or min(im.size) < 700:
                raise ValueError(f"{key} 底图分辨率不符")
            im.verify()
        if sha256(path) != row["image_sha256"]:
            raise ValueError(f"{key} 底图哈希变化")
    return {r["room"]: r for r in rows}


def bake(floor, capture, source_dir, out_dir):
    reports = validate_capture(floor, capture, source_dir)
    summary = make_summary(floor, capture)
    for room in summary["rooms"]:
        output = draw_room(room, reports[room["key"]], source_dir, out_dir)
        room["image_sha256"] = sha256(output)
        print(f"{room['key']:10s} {output.name} ({len(room['boxes'])} boxes)")
    write_json(Path(out_dir) / SUMMARY, summary)
    return summary


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--level", choices=SUPPORTED_LEVELS, default=DEFAULT_LEVEL)
    args = parser.parse_args()
    target = target_for(args.level)
    floor = load_floor(args.level)
    capture = read_json(target.directory / CAPTURE_MANIFEST)
    out = work_path(f"outputs/expedition{target.number}_spawn_atlas/bake_preview/marker").parent
    bake(floor, capture, target.directory, out)
    print(f"仅生成工程外候选: {out}")


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    main()
