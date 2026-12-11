# -*- coding: utf-8 -*-
"""远征00/01怪物刷新图的统一生成/检查入口（默认仍为01）。

默认复用目标关卡已配准的底图；--reuse-shared-capture 可用已核验的共享房图建立00底图。
--capture 用真实渲染器重拍，在进程启动前隔离档案。完整候选通过后才更新正式文档；--check 不写文件。
"""
from __future__ import annotations

import argparse
import base64
from datetime import datetime
from html import escape
import io
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

from PIL import Image
import bake_exp01_spawn_overlay as atlas
from workspace_paths import PROJECT_ROOT as ROOT, work_path

MAX_SIDE = 900
QUALITY = 82
PROCESS_LINK = "../../关卡设计与制作流程.md#53-怪物刷新图制作与归档规范"
ASSET_LINK = "spawn_atlas/floor_00/"
MODE = {"none": "无预置编成", "preplaced": "一次预置", "boxes": "盒式编成", "timed": "踩点遭遇", "boss": "首领 / 增援"}


def display(parts):
    cells = []
    for p in parts:
        kind = atlas.part_kind(p)
        name = atlas.part_name(p)
        n = atlas.bounds_text([p["n"], p["hi"] or p["n"]])
        color = atlas.KIND.get(kind, "#a4b6c7")
        notes = []
        if "effective_delay_sec" in p and p["effective_delay_sec"]:
            notes.append(f"延迟 {atlas.fmt(p['effective_delay_sec'])}s")
        if "min_player_distance_m" in p:
            notes.append(f"距玩家≥{atlas.fmt(p['min_player_distance_m'])}m")
        if p.get("spawn_vfx_asset_id"):
            notes.append("含入场表现")
        detail = f"<small>（{escape('；'.join(notes))}）</small>" if notes else ""
        cells.append(f'<span class="monster" style="--kind:{color}" title="{escape(kind, quote=True)}">{escape(name)} ×{n}</span>{detail}')
    return "<span class=plus> + </span>".join(cells)


def aggregate_parts(parts):
    """汇总同类声明的数量区间，保留随机池而不展开为多只怪。"""
    totals = {}
    for part in parts:
        key = (part["t"], tuple(part.get("type_pool", [])))
        if key not in totals:
            totals[key] = {"t": part["t"], "n": 0, "hi": 0}
            if part.get("type_pool"):
                totals[key]["type_pool"] = part["type_pool"]
        row = totals[key]
        row["n"] += part["n"]
        row["hi"] += part["hi"] if part["hi"] is not None else part["n"]
    for row in totals.values():
        if row["hi"] == row["n"]:
            row["hi"] = None
    return list(totals.values())


def room_parts(room):
    return [p for stage in room["stages"] for p in stage["parts"]]


def pair(value):
    return "(" + ", ".join(atlas.fmt(v) for v in value) + ")"


def dimension(value):
    return " × ".join(atlas.fmt(v) for v in value) + " m"


def metrics(pairs):
    return '<div class="metrics">' + "".join(f'<div><small>{escape(k)}</small><strong>{escape(str(v))}</strong></div>' for k, v in pairs) + "</div>"


def table(headers, rows):
    return '<div class="table"><table><thead><tr>' + "".join(f"<th>{escape(h)}</th>" for h in headers) + "</tr></thead><tbody>" + "".join("<tr>" + "".join(f"<td>{v}</td>" for v in r) + "</tr>" for r in rows) + "</tbody></table></div>"


def chips(values):
    return '<div class="chips">' + "".join(f'<span>{escape(str(v))}</span>' for v in values) + '</div>' if values else ""


def box_panel(room):
    boxes = room["boxes"]
    if not boxes:
        return ""
    rows = []
    for b in boxes:
        center = pair(b["c"])
        angle = f" · {atlas.fmt(b['rotation_deg'])}°" if b["rotation_deg"] else ""
        override = "<small> 实例覆盖</small>" if b["over"] else ""
        rows.append([f"#{b['i']}", escape(center), escape(dimension(b['s']) + angle), display(b["parts"]) + override, atlas.bounds_text(b["total"])])
    return '<h3>刷怪盒 · 作者声明位置</h3>' + table(["盒号", "中心 x,z", "宽×深", "编成", "只数"], rows)


def trigger_panel(room):
    trigger = room["trigger"]
    if not trigger:
        return ""
    names = {"box": "矩形盒", "circle": "圆形", "band": "整轴带", "door_entries": "门内侧带"}
    rows = []
    for zone in trigger["zones"]:
        for region in zone["regions"]:
            shape = zone["shape"]
            params = [f"中心 {pair(region['center'])}"]
            params.append(f"半径 {atlas.fmt(region['radius'])}m" if region["shape"] == "circle" else dimension(region["size"]))
            if shape == "door_entries":
                params.append(f"内缩 {atlas.fmt(zone['inset'])}m / 深 {atlas.fmt(zone['depth'])}m")
            elif shape == "band":
                params.append(f"铺满 {zone['axis'].upper()} 轴")
            rows.append(["触发" + region["label"], names[shape], escape("；".join(params)), escape(region["origin_port"] or "—"), escape(region.get("spawn_side", "—"))])
    note = "任一区命中启动本房同一遭遇；出怪侧按命中区的配置入口解释。" if trigger["opposite_entry"] else "橙区为声明的触发范围。"
    return '<h3>触发区</h3><p class="small">' + note + " 矩形不自动保证无法绕行。</p>" + table(["区号", "形状", "参数", "入口", "出怪侧"], rows)


def stage_panel(room):
    stages = room["stages"]
    if not stages:
        return ""
    total_max = max(s["total"][1] for s in stages)
    bars = []
    rows = []
    for s in stages:
        segments = "".join(f'<i style="width:{(p["hi"] or p["n"]) / max(1, total_max) * 100:.4f}%;background:{atlas.KIND.get(atlas.part_kind(p), "#8fa2b5")}" title="{escape(atlas.part_name(p), quote=True)}"></i>' for p in s["parts"])
        label = f"阶段 {s['i']}"
        bars.append(f'<div class="wave"><span>{label}</span><div class="bar">{segments}</div><span>{atlas.bounds_text(s["total"])}</span></div>')
        called = " / ".join(f"#{i}" for i in s["boxes"]) if "boxes" in s else "显式怪种"
        # 对盒式阶段保留盒表的逐项明细，不重复列几遍同一大清单。
        rows.append([label, escape(called), display(s["parts"]) if "boxes" not in s else "见上表逐盒编成", atlas.bounds_text(s["total"])])
    note = "按上限绘制；仅是配置模板，不是实际累计生成数量。" if room["mode"] == "timed" else "声明编成；随机区间按上界绘制。"
    return '<h3>阶段编成</h3><p class="small">' + note + '</p><div class="waves">' + "".join(bars) + "</div>" + table(["阶段", "调用", "内容", "模板只数"], rows)


def reinforcement_panel(room):
    r = room["boss_reinforcement"]
    if not r.get("enabled"):
        return ""
    fields = [("启动", f"{atlas.fmt(r['activation_delay_sec'])} s"), ("初始每轮", r["initial_count"]),
              ("每轮上限", r["max_count_per_round"]), ("初始间隔", f"{atlas.fmt(r['initial_interval_sec'])} s"),
              ("最小间隔", f"{atlas.fmt(r['min_interval_sec'])} s"), ("存活上限", r["max_reinforcement_alive"])]
    rows = [[escape(str(row.get("side", ""))), atlas.fmt(row["x_m"]), escape(", ".join(atlas.fmt(z) for z in row["z_m"])), atlas.fmt(row.get("height_m", 0))] for row in r["spawn_rows"]]
    return '<h3>首领独立增援</h3>' + metrics(fields) + '<p class="small">请求类型：' + escape(str(r.get("enemy_request_type", "—"))) + "；增援不计入初始首领盒。" + '</p>' + table(["排", "x (m)", "z (m)", "高度 (m)"], rows)


def rules_panel(room, context=None):
    e = room["encounter"]
    out = []
    if "min_player_distance_m" in e:
        out.append(f"玩家最小距离 {atlas.fmt(e['min_player_distance_m'])}m")
    if room["mode"] == "preplaced":
        out.append("一次性预置：有效延迟 0s")
    if room["mode"] == "timed":
        if e.get("seal_room"):
            out.append("触发封门")
        out += [f"冻结 {atlas.fmt(e.get('freeze_player_sec', 0))}s", f"准备 {atlas.fmt(e.get('preparation_sec', 0))}s", f"首批等待 {atlas.fmt(e.get('start_delay_sec', 0))}s", f"间歇 {atlas.fmt(e.get('intermission_sec', 0))}s"]
        if e.get("stage_advance") == "clear":
            out.append("清批推进")
        if e.get("repeat_last_stage"):
            out.append("末模板循环")
        if e.get("deadline_behavior") == "close_dispatch_and_clear":
            out.append("截止停止派发，残怪清零后完成")
        if e.get("alert_style"):
            out.append("告警：" + str(e["alert_style"]))
        if e.get("requires_event_resolution") is False:
            out.append("事件交互不作为战斗结束条件")
    s = room["strong_variant"]
    if s["suppressed"]:
        out.append("关闭随机强化；显式强化照常")
    elif s["enabled"] and room["mode"] in ("boxes", "preplaced"):
        out.append(f"支持变种的普通怪随机强化概率 {atlas.fmt(float(s['chance']) * 100)}%")
    if context and room["mode"] == "preplaced":
        parts = room_parts(room)
        if not room["trigger"]:
            out.append("无踩点触发盒 / 无限时截止")
        if e.get("authored_box_direct"):
            out.append("原手摆盒内直接布点；无实时落点检测，不跨盒补点")
        elif context["scene_flags"]["require_entry_reachable_spawns"]:
            out.append("实际入门连通走面复核；合法落点不足时按运行规则补点或拒绝")
        if any(p.get("crt_start_powered") for p in parts):
            out.append("CRT 初始通电 active → idle")
        if any(p.get("type_pool") for p in parts):
            out.append("怪种池按本局房间专属随机流选取；池成员不累计")
        if not s["enabled"]:
            out.append("随机强化关闭")
        if e.get("requires_event_resolution") is False:
            out.append("肃清后事件交互可选")
        if context["mimic_chance_by_room"].get(room["key"]) == 0:
            out.append("普通箱拟态关闭")
    return '<h3>规则与流程</h3>' + chips(out) if out else ""


def preplaced_details(room, context):
    if not context or room["mode"] != "preplaced":
        return ""
    parts = aggregate_parts(room_parts(room))
    flow = "进房 → 一次预置 → 肃清 → 门可开启"
    return '<h3>本房怪种汇总</h3><div class="composition">' + display(parts) + '</div><p class="small">' + flow + '</p>'


def boss_phase_panel(room, context):
    if not context or room["mode"] != "boss":
        return ""
    b = context["boss_phases"]
    fields = [("首阶段", f"{b['initial_hp']} HP"), ("武装平台", f"{b['arm_count']} 臂"),
              ("单臂生命", f"{b['arm_hp']} HP"), ("周界部件", f"{b['sentry_count']} 座")]
    rows = [["第一阶段", f"显示器首领 <small>{escape(b['initial_content_id'])}</small>"],
            ["接管演出", "第一阶段结束后进入武装平台遭遇"],
            ["第二阶段", f"{b['arm_count']} 个独立机械臂；{b['sentry_count']} 座周界枪架属于平台部件，不计作普通刷怪"],
            ["结算", "二阶段及最终停机完成后结算，开放撤离通行"]]
    return '<h3>两阶段首领 · 独立遭遇</h3>' + metrics(fields) + table(["流程", "内容"], rows) + '<p class="small">左图只表示静态深井结构、首阶段刷怪盒及增援点，动态武装位置不作为预置刷怪点。<a href="../../远征01武装平台首领设计.md">查阅武装平台首领设计</a></p>'


CSS = """
:root{color-scheme:dark;--bg:#080a0d;--card:#111820;--line:#283645;--text:#e9eff6;--dim:#94a7ba;--blue:#7ee0ff;--orange:#ffc06a}
*{box-sizing:border-box}html,body{margin:0;height:100%;background:var(--bg);color:var(--text);font:14px/1.55 'Microsoft YaHei','PingFang SC',system-ui,sans-serif}body{display:flex;flex-direction:column}a{color:var(--blue);text-decoration:none}a:hover{text-decoration:underline}button,select{font:inherit;color:var(--text);background:#16212c;border:1px solid var(--line);border-radius:4px;padding:7px 10px}button{cursor:pointer}button:disabled{opacity:.35;cursor:default}header,footer{flex:none;display:flex;align-items:center;gap:16px;padding:11px 24px;border-bottom:1px solid var(--line);background:#0c1117}header .brand{font-weight:700;letter-spacing:.06em}header .meta{margin-left:auto;font-size:12px;color:var(--dim)}footer{border-top:1px solid var(--line);border-bottom:none}footer .pos{margin-left:auto;color:var(--dim)}#deck{flex:1;min-height:0;overflow:auto;scroll-snap-type:y proximity}section{scroll-snap-align:start;min-height:100%;padding:24px;max-width:1500px;margin:0 auto}.hero{display:flex;flex-direction:column;justify-content:center;gap:20px}.hero h1{margin:0;font-size:34px;line-height:1.3}.eyebrow{font-size:12px;color:var(--blue);letter-spacing:.18em}.hero p{max-width:1000px;color:var(--dim);margin:0;font-size:15px}.hero .navlinks{display:flex;flex-wrap:wrap;gap:13px}.navlinks a,.jump{padding:8px 12px;border:1px solid var(--line);border-radius:4px;background:#111a23}.flow{display:grid;grid-template-columns:repeat(auto-fit,minmax(88px,1fr));gap:8px}.node{display:flex;flex-direction:column;align-items:center;padding:14px 5px;gap:5px;border:1px solid var(--line);border-radius:5px;text-align:center;background:#101720;color:var(--text)}.node b{font:600 16px Consolas,monospace}.node small{font-size:11px;color:var(--dim)}.node.preplaced,.node.boss{border-color:#9a4747}.node.timed{border-color:#a1753d}.legend{display:flex;flex-wrap:wrap;gap:9px 18px;color:var(--dim);font-size:13px}.legend span{display:inline-flex;gap:7px;align-items:center}.legend i{width:9px;height:9px;border-radius:3px;background:var(--color)}.room{height:100%;min-height:650px;display:flex;flex-direction:column}.rhead{display:flex;align-items:center;gap:13px;margin-bottom:14px}.rhead h2{font-size:23px;margin:0;line-height:1.25}.rhead .subtitle{margin-top:6px;color:var(--dim);font-size:12px}.mode{margin-left:auto;border:1px solid var(--line);padding:6px 11px;border-radius:4px;font-size:12px;white-space:nowrap}.mode.timed{color:var(--orange);border-color:#775731}.mode.preplaced,.mode.boss{color:#ffa6a0;border-color:#76433e}.grid{display:grid;grid-template-columns:minmax(0,1.1fr) minmax(0,1fr);gap:24px;flex:1;min-height:0}.picture{display:flex;flex-direction:column;min-height:0}.shot{flex:1;min-height:0;display:flex;justify-content:center;align-items:center;background:#05070a;border:1px solid var(--line);border-radius:4px;overflow:hidden}.shot img{display:block;width:100%;height:100%;object-fit:contain}.cap{font-size:12px;color:var(--dim);display:flex;gap:12px;flex-wrap:wrap;margin-top:9px}.cap a{white-space:nowrap}.panel{min-width:0;overflow-y:auto;display:flex;flex-direction:column;gap:10px;padding-right:6px}.panel>*{flex:none}.panel h3{font-size:13px;color:#b8cadc;margin:3px 0 0;letter-spacing:.07em}.lead{padding:12px;background:#111d29;border:1px solid var(--line);border-left:3px solid var(--blue);border-radius:4px;color:#dce8f4}.small{font-size:12px;color:var(--dim);margin:0}.metrics{display:grid;grid-template-columns:repeat(auto-fit,minmax(92px,1fr));gap:1px;background:var(--line);border:1px solid var(--line);border-radius:4px;overflow:hidden}.metrics>div{background:#121c26;padding:9px 11px;min-width:0}.metrics small{display:block;color:var(--dim);font-size:11px}.metrics strong{display:block;font-size:18px;font-family:Consolas,'Microsoft YaHei',monospace;margin-top:4px;overflow-wrap:anywhere}.table{background:var(--card);border:1px solid var(--line);border-radius:4px;overflow-x:auto}table{width:100%;border-collapse:collapse;font-size:12px}th,td{padding:7px 8px;text-align:left;border-bottom:1px solid #24313f;vertical-align:top}th{color:#9db0c3;font-weight:500}td:first-child{white-space:nowrap;color:var(--blue)}td small{color:var(--dim);font-size:11px}.monster{color:#e7eef8;border-bottom:2px solid var(--kind);display:inline-block;white-space:nowrap;font-weight:600}.plus{color:#718397}.chips{display:flex;gap:6px;flex-wrap:wrap}.chips span{background:#17222e;border:1px solid var(--line);padding:4px 7px;border-radius:4px;color:#b9cadb;font-size:12px}.waves{display:flex;flex-direction:column;gap:6px}.wave{display:grid;grid-template-columns:55px minmax(0,1fr) 45px;align-items:center;gap:8px;font-size:12px;color:var(--dim)}.wave>span:last-child{text-align:right}.bar{height:11px;background:#192532;border-radius:2px;display:flex;overflow:hidden}.bar i{display:block;height:100%}.footnote{padding:12px;background:#111820;border:1px solid var(--line);color:var(--dim);font-size:12px;border-radius:4px}#deck,.panel{scrollbar-color:#314252 #0c1219;scrollbar-width:thin}#jump{max-width:260px}kbd{font:12px Consolas,monospace;border:1px solid var(--line);border-radius:3px;padding:2px 4px}.doclinks{font-size:12px}
@media(max-width:1020px){header{flex-wrap:wrap;gap:8px;padding:8px 12px}header .meta{display:none}section{padding:16px}.room{height:auto;min-height:100%}.grid{grid-template-columns:1fr;gap:16px}.shot{height:min(62vh,640px);min-height:250px}.panel{overflow:visible;padding:0}.rhead h2{font-size:20px}.hero h1{font-size:27px}footer{padding:8px;gap:8px}footer .hint{display:none}#jump{max-width:150px}.mode{font-size:11px}}@media print{body{display:block;height:auto}header,footer{display:none}#deck{overflow:visible;height:auto}section.room{height:auto;min-height:0;page-break-before:always}.grid{display:block}.shot{height:420px}.panel{overflow:visible}}
"""

JS = """
(()=>{const deck=document.getElementById('deck'), pages=[...deck.querySelectorAll('section')], prev=document.getElementById('prev'), next=document.getElementById('next'), jump=document.getElementById('jump'), pos=document.getElementById('position');let active=0;
function sync(){const target=deck.getBoundingClientRect().top+deck.clientHeight*.2;let index=0;pages.forEach((p,i)=>{if(p.getBoundingClientRect().top<=target)index=i});active=index;prev.disabled=index===0;next.disabled=index===pages.length-1;jump.value=pages[index].id;pos.textContent=(index+1)+' / '+pages.length;}
function go(i){i=Math.max(0,Math.min(pages.length-1,i));const page=pages[i];page.scrollIntoView({block:'start',behavior:'instant'});history.replaceState(null,'','#'+page.id);sync();}
function fromHash(){const id=location.hash.slice(1);const at=pages.findIndex(p=>p.id===id);if(at>=0){pages[at].scrollIntoView({block:'start'});}sync();}
deck.addEventListener('scroll',sync,{passive:true});window.addEventListener('resize',sync);prev.onclick=()=>go(active-1);next.onclick=()=>go(active+1);jump.onchange=()=>go(pages.findIndex(p=>p.id===jump.value));document.addEventListener('keydown',e=>{if(e.altKey||e.ctrlKey||e.metaKey||['INPUT','SELECT','TEXTAREA','BUTTON'].includes(document.activeElement.tagName))return;const key=e.key;if(['ArrowRight','PageDown','ArrowLeft','PageUp','Home','End'].includes(key)){e.preventDefault();go(key==='Home'?0:key==='End'?pages.length-1:active+(['ArrowRight','PageDown'].includes(key)?1:-1));}});window.addEventListener('hashchange',fromHash);window.addEventListener('load',fromHash);fromHash();})();
"""


def image_url(path, full=False):
    if full:
        data = Path(path).read_bytes()
    else:
        with Image.open(path) as src:
            im = src.convert("RGB")
        im.thumbnail((MAX_SIDE, MAX_SIDE), Image.Resampling.LANCZOS)
        buf = io.BytesIO()
        im.save(buf, "JPEG", quality=QUALITY, optimize=True, progressive=True)
        data = buf.getvalue()
    return "data:image/jpeg;base64," + base64.b64encode(data).decode("ascii")


def room_section(r, url, context=None):
    mode = r["mode"]
    e = r["encounter"]
    title = f'{r["key"]} · {r["name"]}'
    if mode == "timed":
        duration = atlas.fmt(e.get("duration_sec", 0))
        lead = "踩点后启动配置的限时遭遇；模板数、并发存活上限与实际派发数分开统计。"
        values = [("战斗窗口", duration + " s" if float(duration) > 0 else "无固定截止"), ("存活上限", e.get("max_alive", "未声明")), ("模板数", len(r["stages"])), ("末模板只数", atlas.bounds_text(r["stages"][-1]["total"]) if r["stages"] else "—")]
    elif mode in ("preplaced", "boxes", "boss"):
        lo = sum(b["total"][0] for b in r["boxes"])
        hi = sum(b["total"][1] for b in r["boxes"])
        lead = "首领初始声明与独立增援分开显示。" if mode == "boss" else "按盒配置出图；盒心为作者声明，实际安全落点以游戏运行验收为准。"
        values = [("声明总量", atlas.bounds_text([lo, hi])), ("刷怪盒数", len(r["boxes"])), ("阶段数", len(r["stages"]))]
    else:
        lead = "本层房表未声明预置刷怪盒或踩点遭遇，不代表所有独立任务、撤离或支线事件均无生成。"
        values = [("预置盒", 0), ("本房声明怪数", 0)]
    if context:
        if mode == "preplaced":
            lead = "进房后按本房声明的刷怪盒一次性预置，无踩点等待和限时截止。盒心不是实际出生点。"
            values = [("预置怪数", atlas.bounds_text([lo, hi])), ("刷怪盒数", len(r["boxes"])), ("预置批数", len(r["stages"]))]
        elif mode == "boss":
            lead = "先进入显示器首领遭遇，独立增援与武装平台二阶段另列，不计入初始刷怪只数。"
            values = [("初始首领数", atlas.bounds_text([lo, hi])), ("首领盒数", len(r["boxes"])),
                      ("增援点数", sum(len(row["z_m"]) for row in r["boss_reinforcement"].get("spawn_rows", [])))]
        elif r["key"] == "entry" and mode == "none":
            lead = "入口安全屋不配置普通刷怪盒或踩点遭遇。"
        elif r["key"] == "extraction" and mode == "none" and not context["scene_flags"]["expedition_extraction_defense_enabled"]:
            lead = "撤离屋无预置编成，撤离拦截遭遇关闭；原撤离读条与结算保留。"
    tmpl = r["template_id"] + (" / " + r["template_variant"] if r["template_variant"] else "")
    detail = escape(f'{r["content_type"]} · {tmpl} · {dimension(r["size_m"])}')
    key = escape(r["key"], quote=True)
    caption = "白标 = 盒号与数量；橙区 = 触发范围"
    if context:
        caption = "白标 = 盒号与数量；虚线 = 实例覆盖" + ("；红点 = 增援" if mode == "boss" else "")
    return f'''<section class="room" id="s-{key}">
<div class="rhead"><div><div class="eyebrow">FLOOR 00 / {key.upper()}</div><h2>{escape(title)}</h2><div class="subtitle">{detail}</div></div><span class="mode {mode}">{MODE[mode]}</span></div>
<div class="grid"><div class="picture"><div class="shot"><img data-room="{key}" alt="{escape(title, quote=True)} 怪物刷新示意" src="{url}"></div><div class="cap"><span>真实静态美术 · 正交顶视 · L2 作者帧</span><a href="{ASSET_LINK}{r['image']}">高清标注图</a><a href="{ASSET_LINK}{r['topdown']}">无标注底图</a><span>{caption}</span></div></div>
<div class="panel"><div class="lead">{lead}</div>{metrics(values)}{preplaced_details(r, context)}{trigger_panel(r)}{box_panel(r)}{stage_panel(r)}{reinforcement_panel(r)}{boss_phase_panel(r, context)}{rules_panel(r, context)}<div class="footnote">声明范围不等于导航、物理落点或运行实到结果。黑色中庭、桥下及多标高部分须结合正式场景判读。本页不修改游戏配置。</div></div></div></section>'''


def render_page(summary, capture, image_urls):
    target = atlas.target_for(summary["level_id"])
    title = target.title
    doc_link = "../../远征关卡" + target.number + "设计.md"
    rooms = summary["rooms"]
    context = summary.get("level_context")
    nav = ''.join(f'<a class="node {r["mode"]}" href="#s-{escape(r["key"], quote=True)}"><b>{escape(r["key"].replace("room_", "").upper())}</b><small>{escape(r["name"])}</small></a>' for r in rooms)
    used = {atlas.part_kind(p) for r in rooms for p in room_parts(r)}
    legend = ''.join(f'<span><i style="--color:{color}"></i>{escape(atlas.MONSTER_NAMES.get(kind, kind))}</span>' for kind, color in atlas.KIND.items() if kind in used)
    options = '<option value="hero">总览</option>' + ''.join(f'<option value="s-{escape(r["key"], quote=True)}">{escape(r["key"] + " · " + r["name"])}</option>' for r in rooms)
    sections = '\n'.join(room_section(r, image_urls[r["key"]], context) for r in rooms)
    data = json.dumps(summary, ensure_ascii=False, separators=(",", ":")).replace("<", "\\u003c")
    total_boxes = sum(len(r["boxes"]) for r in rooms if r["mode"] != "boss")
    intro = f"本页是关卡设计的正式可视化附件。底图来自正式 Godot 房间的真渲染，按 L2 作者坐标帧统一方向，标注直接烘焙在图片上。适用主路 {len(rooms)} 间房；不含随机秘密子图、独立剧情或撤离事件。读图时以数据声明和场景足迹为准，不把图中区域当作实际安全落点。"
    metric_pairs = [("主路房间", len(rooms)), ("普通盒", total_boxes), ("限时房", sum(r['mode']=='timed' for r in rooms)), ("坐标帧", "L2 作者帧")]
    extra_legend = '<span><i style="--color:#ff8a00"></i>触发区域</span>'
    overview = ""
    source_note = ""
    style = CSS
    if context:
        ordinary = [r for r in rooms if r["mode"] == "preplaced"]
        whole = [p for r in ordinary for p in room_parts(r)]
        totals = aggregate_parts(whole)
        flags = context["scene_flags"]
        intro = (f"远征00当前主路 {len(rooms)} 房的正式刷怪设计附件。采用00独立的编成与怪物属性，"
                 "正式静态美术由01共享。图面使用 L2 作者帧，不是整层实际旋转后的游戏实况。"
                 f"新局固定种子 {flags['run_seed_override']}；标记直刷的手摆盒直接使用盒内落点，踩点倒计时仍走安全校验。")
        metric_pairs = [("主路房间", len(rooms)), ("普通刷怪盒", total_boxes),
                        ("普通房预置总数", atlas.bounds_text(atlas.total_bounds(whole))),
                        ("一次预置房", len(ordinary))]
        extra_legend = '<span><i style="--color:#be2d2d"></i>首领增援点</span>'
        if any(r["trigger"] for r in rooms):
            extra_legend += '<span><i style="--color:#ff8a00"></i>触发区域</span>'
        overview = ('<div class="overview"><b>普通房编成合计</b><div class="composition">' + display(totals) + '</div>'
                    '<p class="small">干扰者池每条目只抽取一种；数量是池内总只数，不把 A/B/C 候选重复计数。'
                    '首领初始编成、增援和平台二阶段不计入普通房合计。</p></div>')
        if not flags["expedition_secret_combat_enabled"] and not flags["expedition_extraction_defense_enabled"]:
            overview += chips(["秘密子图战斗关闭", "撤离拦截关闭"])
        if ordinary and all(not r["strong_variant"]["enabled"] for r in ordinary):
            overview += chips(["随机强化关闭"])
        if capture.get("reuse"):
            source_note = "（共享静态底图已通过场景依赖、端口坐标与逐图哈希核验，保留原捕获时点）"
        style += "\n.overview{background:var(--card);border:1px solid var(--line);border-radius:4px;padding:12px 14px}.overview b{font-size:13px;color:#b8cadc}.composition{line-height:1.9}.overview .composition{margin:5px 0}.overview .small{font-size:12px}.panel>.composition{padding:7px 10px;background:var(--card);border:1px solid var(--line);border-radius:4px}\n"
    hero = f'''<section id="hero" class="hero"><div class="eyebrow">CLOSEAI DATABASE / EXPEDITION {target.number} / FLOOR 00</div><h1>{title}</h1><p>{intro}</p>{metrics(metric_pairs)}<div class="navlinks"><a href="{doc_link}">返回关卡主设计</a><a href="{PROCESS_LINK}">刷新图制作规范</a><a href="{ASSET_LINK}spawn_summary.json">编成数据摘要</a><a href="{ASSET_LINK}capture_manifest.json">截图与相机清单</a></div>{overview}<div class="legend">{legend}{extra_legend}<span><i style="--color:#00a4e0"></i>已连接端口</span><span><i style="--color:#5b6d80"></i>未连接端口</span></div><div class="flow">{nav}</div><div class="footnote">点击房号直接查看，或滚动及按方向键翻页。底图捕获：{escape(capture['captured_at'])}{source_note}；配置源 SHA-256：<code>{summary['floor_sha256'][:16]}…</code>。本页离线可读；高清附件和文档回链随关卡目录保存。</div></section>'''
    return f'''<!DOCTYPE html>
<html lang="zh-CN"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>{title}</title><style>{style}</style></head><body><header><a class="brand" href="#hero">远征{target.number} · 怪物刷新图</a><a class="doclinks" href="{doc_link}">关卡设计</a><span class="meta">L2 作者帧 · 正式美术静态顶视</span></header><main id="deck">{hero}\n{sections}</main><footer><button id="prev">‹ 上一房</button><button id="next">下一房 ›</button><select id="jump" aria-label="跳转房间">{options}</select><span class="hint">滚动 / <kbd>←</kbd> <kbd>→</kbd> / <kbd>PgUp</kbd> <kbd>PgDn</kbd></span><span class="pos" id="position"></span></footer><script type="application/json" id="spawn-data">{data}</script><script>{JS}</script></body></html>\n'''


def check_page(page, summary, capture):
    text = Path(page).read_text(encoding="utf-8")
    match = re.search(r'<script type="application/json" id="spawn-data">(.*?)</script>', text, re.S)
    if not match or json.loads(match.group(1)) != summary:
        raise ValueError("网页内嵌数据与编成摘要不一致")
    urls = dict(re.findall(r'<img data-room="([^"]+)" alt="[^"]*" src="(data:image/jpeg;base64,[^"]+)">', text))
    if list(urls) != [r["key"] for r in summary["rooms"]]:
        raise ValueError("网页图片覆盖或排序不符")
    for key, url in urls.items():
        with Image.open(io.BytesIO(base64.b64decode(url.split(',', 1)[1], validate=True))) as im:
            if min(im.size) <= 0:
                raise ValueError(f"{key} 网页图片无效")
            im.verify()
    if text != render_page(summary, capture, urls):
        raise ValueError("网页结构、图表或文字与生成器不一致，请重新生成")
    return urls


def reuse_shared_capture(floor, staging):
    """Reuse only verified real room renders, never the other level's spawn overlays."""
    target = atlas.target_for(floor["level_id"])
    if target.layout_level_id == target.level_id:
        raise ValueError("本关没有另一个已登记的共享房图来源")
    source_target = atlas.target_for(target.layout_level_id)
    source_floor = atlas.load_floor(source_target.level_id)
    manifest = source_target.directory / atlas.CAPTURE_MANIFEST
    source_capture = atlas.read_json(manifest)
    atlas.validate_capture(source_floor, source_capture, source_target.directory)
    if (atlas.geometry_digest(floor) != source_capture["geometry_sha256"]
            or atlas.scene_hashes(floor) != source_capture["scene_dependencies"]):
        raise ValueError("共享房图的几何、端口或美术依赖已经不同，必须按本关重新拍摄")
    for row in source_capture["rooms"]:
        shutil.copy2(source_target.directory / row["file"], staging / row["file"])
    capture = dict(source_capture, level_id=target.level_id,
                   capture_kind="verified_reuse_of_shared_static_packed_scene_capture",
                   reuse={"from_level_id": source_target.level_id,
                          "source_manifest": manifest.relative_to(ROOT).as_posix(),
                          "source_manifest_digest": atlas.json_digest(source_capture),
                          "captured_at": source_capture["captured_at"],
                          "geometry_sha256": source_capture["geometry_sha256"]})
    atlas.validate_capture(floor, capture, staging)
    atlas.write_json(staging / atlas.CAPTURE_MANIFEST, capture)
    print(f"SHARED_CAPTURE_OK rooms={len(capture['rooms'])} from={source_target.level_id} to={target.level_id}")
    return capture


def capture_rooms(floor, staging, exe):
    before = atlas.scene_hashes(floor)
    geometry = atlas.geometry_digest(floor)
    target = atlas.target_for(floor["level_id"])
    env = os.environ.copy()
    env["SS_SPAWN_ATLAS_LEVEL_ID"] = target.level_id
    env["SS_SPAWN_ATLAS_CAPTURE_DIR"] = staging.as_posix()
    for var in ("APPDATA", "LOCALAPPDATA", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME"):
        isolated = staging / "isolated_profile" / var.lower()
        isolated.mkdir(parents=True, exist_ok=True)
        env[var] = str(isolated)
    log = staging / "capture.log"
    command = [exe, "--path", str(ROOT), "--resolution", "1400x1400",
               "--script", "res://scripts/capture_exp01_room_topdown.gd"]
    print(f"真实渲染捕获日志: {log}", flush=True)
    with log.open("w", encoding="utf-8") as stream:
        result = subprocess.run(command, cwd=ROOT, env=env, stdout=stream,
                                stderr=subprocess.STDOUT, timeout=300, check=False)
    text = log.read_text(encoding="utf-8", errors="replace")
    errors = [line.strip() for line in text.splitlines()
              if re.match(r"^\s*(?:SCRIPT )?ERROR:", line) or "SPAWN_ATLAS_CAPTURE_ERROR:" in line]
    marker = f"EXP{target.number}_TOPDOWN_DONE {len(floor['rooms'])}/{len(floor['rooms'])}"
    if result.returncode != 0 or errors or marker not in text:
        raise ValueError(f"捕获未通过：exit={result.returncode}，errors={errors[:8]}；见 {log}")
    if atlas.scene_hashes(floor) != before or atlas.load_floor(target.level_id) != floor:
        raise ValueError("捕获期间输入发生变化，保留原正式图鉴")
    rows = atlas.read_json(staging / "capture_report.json")
    for row in rows:
        if row.get("ok"):
            row["image_sha256"] = atlas.sha256(staging / row["file"])
    capture = {"schema": "shellstorm2.design.spawn_capture.v1", "level_id": floor["level_id"],
               "floor_index": floor["floor_index"], "coordinate_frame": "L2_author_x_right_z_down",
               "capture_kind": "isolated_real_render_of_static_packed_scenes",
               "captured_at": datetime.now().astimezone().isoformat(timespec="seconds"),
               "geometry_sha256": geometry, "scene_dependencies": before, "rooms": rows}
    atlas.validate_capture(floor, capture, staging, dependencies=before)
    atlas.write_json(staging / atlas.CAPTURE_MANIFEST, capture)
    print(marker)
    return capture


def validate_package(floor, directory, page):
    capture = atlas.read_json(directory / atlas.CAPTURE_MANIFEST)
    atlas.validate_capture(floor, capture, directory)
    summary = atlas.read_json(directory / atlas.SUMMARY)
    if summary != atlas.make_summary(floor, capture, directory):
        raise ValueError("设计数据、标注图或摘要已有变化；须重新生成")
    urls = check_page(page, summary, capture)
    for room in summary["rooms"]:
        path = directory / room["image"]
        with Image.open(path) as im:
            im.verify()
        if urls[room["key"]] not in (image_url(path), image_url(path, full=True)):
            raise ValueError(f"{room['key']} 网页内嵌图片与高清附件不一致")
    return summary


def publish_package(staging, summary):
    """完整候选通过检查后才替换，网页最后提交；发生写入异常时恢复原文件。"""
    publication = atlas.target_for(summary["level_id"])
    directory = publication.directory
    design = publication.doc_dir.parent.parent / ("远征关卡" + publication.number + "设计.md")
    if not publication.doc_dir.parent.is_dir() or not design.is_file():
        raise ValueError("正式关卡文档目录或主设计不存在")
    directory.mkdir(parents=True, exist_ok=True)
    names = [r[name] for r in summary["rooms"] for name in ("topdown", "image")]
    names += [atlas.CAPTURE_MANIFEST, atlas.SUMMARY]
    ignore = staging / ".gdignore"
    ignore.write_text("", encoding="utf-8")
    pairs = [(staging / name, directory / name) for name in names]
    pairs += [(ignore, directory.parent / ".gdignore"), (staging / publication.page.name, publication.page)]
    saved = staging / "previous_publication"
    saved.mkdir(exist_ok=True)
    originals = {}
    for i, (_, target) in enumerate(pairs):
        if target.exists():
            backup = saved / f"{i:03d}_{target.name}"
            shutil.copy2(target, backup)
            originals[target] = backup
    completed = []
    def replace(source, target):
        with tempfile.NamedTemporaryFile(dir=target.parent, prefix=".atlas-", delete=False) as stream:
            tmp = Path(stream.name)
            with source.open("rb") as src:
                shutil.copyfileobj(src, stream)
        os.replace(tmp, target)
    try:
        for source, target in pairs:
            replace(source, target)
            completed.append(target)
    except OSError:
        for target in reversed(completed):
            if target in originals:
                replace(originals[target], target)
            else:
                target.unlink()
        raise


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--level", choices=atlas.SUPPORTED_LEVELS, default=atlas.DEFAULT_LEVEL,
                        help="目标关卡（兼容原命令，默认 expedition_01）")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--capture", action="store_true", help="真实渲染重新捕获所有房间底图")
    mode.add_argument("--reuse-shared-capture", action="store_true", help="经配准和哈希核验后复用共享正式房图")
    mode.add_argument("--check", action="store_true", help="只读检查正式图鉴与源、图像、摘要的一致性")
    parser.add_argument("--godot", help="Godot 控制台可执行文件的完整路径（仅 --capture 使用）")
    parser.add_argument("--full", action="store_true", help="网页直接内嵌高清标注图")
    args = parser.parse_args()
    target = atlas.target_for(args.level)
    floor = atlas.load_floor(target.level_id)
    if args.check:
        summary = validate_package(floor, target.directory, target.page)
        print(f"SPAWN_ATLAS_CHECK_OK rooms={len(summary['rooms'])} page={target.page}")
        return
    parent = work_path(f"outputs/expedition{target.number}_spawn_atlas/marker").parent
    staging = Path(tempfile.mkdtemp(prefix="build_", dir=parent))
    print(f"候选目录: {staging}", flush=True)
    if args.capture:
        exe = args.godot or os.getenv("GODOT_BIN") or shutil.which("godot")
        if not exe:
            raise ValueError("请通过 --godot 或 GODOT_BIN 指定已安装的 Godot 控制台程序")
        capture = capture_rooms(floor, staging, exe)
    elif args.reuse_shared_capture:
        capture = reuse_shared_capture(floor, staging)
    else:
        capture = atlas.read_json(target.directory / atlas.CAPTURE_MANIFEST)
        atlas.validate_capture(floor, capture, target.directory)
        for row in capture["rooms"]:
            shutil.copy2(target.directory / row["file"], staging / row["file"])
        shutil.copy2(target.directory / atlas.CAPTURE_MANIFEST, staging / atlas.CAPTURE_MANIFEST)
    summary = atlas.bake(floor, capture, staging, staging)
    urls = {r["key"]: image_url(staging / r["image"], args.full) for r in summary["rooms"]}
    page = staging / target.page.name
    page.write_text(render_page(summary, capture, urls), encoding="utf-8", newline="\n")
    if atlas.load_floor(target.level_id) != floor:
        raise ValueError("生成期间关卡设计源发生变化，不覆盖正式文档")
    validate_package(floor, staging, page)
    publish_package(staging, summary)
    print(f"SPAWN_ATLAS_BUILD_OK rooms={len(summary['rooms'])} html_bytes={target.page.stat().st_size} page={target.page}")


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    try:
        main()
    except (OSError, ValueError, KeyError, subprocess.TimeoutExpired) as exc:
        print(f"SPAWN_ATLAS_ERROR: {exc}", file=sys.stderr)
        raise SystemExit(1) from exc