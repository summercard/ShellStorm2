"""Check editable room policy and module ownership without launching the game."""
import json
import math
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
RESOURCE = "data/level_plans/expedition_surplus.tres"


def validate_resource(source):
    if "res://src/world3d/ExpeditionSurplusPolicy.gd" not in source:
        raise ValueError("missing policy script")
    fields = dict(re.findall(r"(?m)^(\w+)\s*=\s*(.+)$", source))
    ratio = float(fields["ratio"])
    low, high = int(fields["min_extra"]), int(fields["max_extra"])
    if not math.isfinite(ratio) or ratio < 0 or not 0 <= low <= high:
        raise ValueError("invalid ratio or bounds")
    excluded = re.fullmatch(r"PackedStringArray\((.*)\)", fields["excluded_types"])
    if not excluded or "BOSS" not in json.loads("[" + excluded[1] + "]"):
        raise ValueError("boss must be excluded")
    # Godot may save dictionaries across several lines.
    targets = re.search(r"(?ms)^targets\s*=\s*(\{[^}]*\})", source)
    if not targets:
        raise ValueError("missing room targets")
    values = json.loads(re.sub(r",\s*}", "}", targets[1]))
    for key, amount in values.items():
        if not key.strip() or type(amount) is not int or amount < 0:
            raise ValueError(f"invalid target for {key}")


def check(root):
    errors = []
    try:
        validate_resource((root / RESOURCE).read_text(encoding="utf-8-sig"))
    except (ValueError, KeyError, OSError) as exc:
        errors.append(f"{RESOURCE}: {exc}")
    for name in ("RoomDetailState", "RoomWaveSchedule", "ExpeditionSurplusPolicy"):
        path = root / "src/world3d" / (name + ".gd")
        code = path.read_text(encoding="utf-8-sig")
        for line_no, line in enumerate(code.splitlines(), 1):
            if re.search(r"\b(BaseManager|GameManager|Dungeon3D|TowerDescent3D|DungeonRoom3D|get_tree)\b", line.split("#")[0]):
                errors.append(f"{name}:{line_no}: room logic depends on world or singleton")
    for name in ("Dungeon3D", "DungeonRoom3D", "TowerDescent3D"):
        code = (root / "src/world3d" / (name + ".gd")).read_text(encoding="utf-8-sig")
        if re.search(r"(?m)^var (?:_wave_spawn_pending|_room_wave_deadlines|_room_wave_remaining|_pending_detail_runtime_state)\b", code):
            errors.append(f"{name}: duplicate room state owner")
        if name == "Dungeon3D" and "res://" + RESOURCE not in code:
            errors.append("Dungeon3D missing surplus configuration")
    return errors


if __name__ == "__main__":
    problems = check(ROOT)
    if problems:
        sys.exit("\n".join(problems))
    print("ROOM_CONTRACTS_OK")
