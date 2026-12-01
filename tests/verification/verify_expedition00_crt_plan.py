import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
FLOOR = ROOT / "data/level_plans/expedition_00/floors/floor_00.json"
LEVEL = ROOT / "data/level_plans/expedition_00/level_plan.json"

CRT = {"crt_lasher", "crt_shooter", "crt_orb", "interferer_a", "interferer_b", "interferer_c"}
ROOMS = [f"room_{i:02d}" for i in range(1, 11)]

def fail(message: str) -> None:
    raise SystemExit(f"EXPEDITION00_CRT_PLAN_FAIL {message}")

floor = json.loads(FLOOR.read_text(encoding="utf-8"))
level = json.loads(LEVEL.read_text(encoding="utf-8"))
rooms = {row["key"]: row for row in floor["rooms"]}

if floor.get("level_id") != "expedition_00":
    fail("wrong level id")
if level.get("level_id") != "expedition_00":
    fail("wrong level plan id")

for room_id in ROOMS:
    room = rooms.get(room_id)
    if room is None:
        fail(f"missing room:{room_id}")
    placements = room.get("spawn_placements", [])
    encounter = room.get("encounter", {})
    if not placements or encounter.get("spawn_mode") != "preplaced":
        fail(f"room is not direct preplaced combat:{room_id}")
    if "trigger" in encounter or encounter.get("hud_countdown") or "duration_sec" in encounter:
        fail(f"countdown/trigger remains:{room_id}")
    for placement in placements:
        for entry in placement.get("spawn_overrides", []):
            kind = entry.get("type", "")
            pool = set(entry.get("type_pool", []))
            if kind == "exploder":
                continue
            if kind and kind not in CRT:
                fail(f"unexpected kind {kind}:{room_id}")
            if pool and pool != {"interferer_a", "interferer_b", "interferer_c"}:
                fail(f"unexpected interferer pool:{room_id}")
            if kind in CRT and not entry.get("crt_start_powered", False):
                fail(f"CRT is not explicitly powered:{kind}:{room_id}")

for room_id in ROOMS[:3]:
    pools = [e for p in rooms[room_id]["spawn_placements"] for e in p.get("spawn_overrides", []) if e.get("type_pool")]
    if pools:
        fail(f"interferer introduced before room_04:{room_id}")
for room_id in ROOMS[3:]:
    pools = [e for p in rooms[room_id]["spawn_placements"] for e in p.get("spawn_overrides", []) if e.get("type_pool")]
    if len(pools) != len(rooms[room_id]["spawn_placements"]):
        fail(f"not exactly one interferer pool per group:{room_id}")

expected = {
    "crt_lasher": (129, 23),
    "crt_shooter": (195, 39),
    "crt_orb": (257, 46),
    "interferer_a": (83, 10),
    "interferer_b": (83, 10),
    "interferer_c": (83, 10),
    "exploder": (164, 39),
}
per_kind = level["monster_rules"]["stats"]["per_kind"]
for kind, values in expected.items():
    actual = per_kind.get(kind, {})
    if (actual.get("hp"), actual.get("damage")) != values:
        fail(f"wrong stats:{kind}:{actual}")
if level["monster_rules"].get("strong_variant", {}).get("enabled"):
    fail("random strong variants remain enabled")

print("EXPEDITION00_CRT_PLAN_OK rooms=10 explicit_active=true direct_preplaced=true")
