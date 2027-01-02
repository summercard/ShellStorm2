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

# Exact formations, including the random endpoints and the initial CRT power states.
formations = [
    (14, dict(melee_chaser=35, crt_lasher=4)),
    (11, dict(melee_chaser=37, exploder=2, crt_shooter=(3, 6))),
    (9, dict(melee_chaser=26, crt_orb=1)),
    (16, dict(melee_chaser=34, ranged_caster=5, crt_shooter=3, exploder=2, fat_zombie03=1)),
    (27, dict(melee_chaser=110, exploder=2, crt_lasher=2, crt_shooter=2, crt_orb=1)),
    (11, dict(melee_chaser=28, pool=3, crt_shooter=3, crt_orb=2)),
    (9, dict(melee_chaser=(28, 37), ranged_caster=4, pool=1)),
    (17, dict(melee_chaser=59, ranged_caster=9, exploder=4)),
    (8, dict(melee_chaser=27)),
    (10, dict(melee_chaser=26, pool=2, fat_zombie03_strong=2)),
]
for room_id, (boxes, roster) in zip(ROOMS, formations, strict=True):
    room = rooms[room_id]
    placements = room["spawn_placements"]
    encounter = room["encounter"]
    if len(placements) != boxes or encounter.get("spawn_mode") != "preplaced":
        fail(f"wrong preplaced layout:{room_id}")
    if "trigger" in encounter or encounter.get("hud_countdown") or "duration_sec" in encounter:
        fail(f"countdown/trigger remains:{room_id}")
    totals = {}
    for placement in placements:
        mult = placement.get("count_multiplier", 1)
        for entry in placement["spawn_overrides"]:
            kind = entry.get("type", "pool")
            if kind == "pool" and set(entry["type_pool"]) != {"interferer_a", "interferer_b", "interferer_c"}:
                fail(f"unexpected interferer pool:{room_id}")
            if kind in CRT or kind == "pool":
                if entry.get("crt_start_powered") is not (room_id not in ("room_01", "room_04")):
                    fail(f"wrong power:{room_id}:{kind}")
            count = entry["count"]
            bounds = (count["min"], count["max"]) if isinstance(count, dict) else (count, count)
            totals[kind] = tuple(a + b * mult for a, b in zip(totals.get(kind, (0, 0)), bounds))
    if totals != {k: (v, v) if isinstance(v, int) else v for k, v in roster.items()}:
        fail(f"wrong formation:{room_id}:{totals}")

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

print("EXPEDITION00_CRT_PLAN_OK rooms=10 explicit_power=true direct_preplaced=true")
