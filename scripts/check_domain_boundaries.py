#!/usr/bin/env python3
"""Reject known private cross-domain access and enforce the progression layer direction."""
from pathlib import Path, PurePosixPath
import argparse
import json
import re


FORBIDDEN = {
    r"\bBaseManager\.data\b": "use a BaseManager command or read-only snapshot",
    r"\bBaseManager\.call\(\s*[\"']_ensure_data[\"']": "do not call BaseManager private initialization",
    r"\bVfxPool3D\._REGISTRY\b": "use VfxPool3D.has_effect/create_unpooled/acquire",
}
DOMAIN = "src/progression/domain/"
APPLICATION = "src/progression/application/"
UI = "src/progression/ui/"
INTEGRATION = "src/progression/integration/"
TOKENS = re.compile(r'"(?:\\.|[^"\\])*"|\'(?:\\.|[^\'\\])*\'|#[^\n]*')
RESOURCE = re.compile(r'\bres://[^"\'\s]+')
GLOBAL_CLASS = re.compile(r"^\s*class_name\s+(\w+)", re.MULTILINE)
PRIVATE_LOOKUP = re.compile(r'\.(?:call|callv|call_deferred|get|set)\s*\(\s*&?["\']_')
PRIVATE_HOST = re.compile(r'\b(?:host|dungeon|player|profile_owner|BaseManager|GameManager)\s*\.\s*_\w+')
TREE_DISCOVERY = re.compile(r"\b(?:get_tree|get_first_node_in_group|get_nodes_in_group)\s*\(")
ENGINE_IO = re.compile(r"\b(?:FileAccess|DirAccess|ResourceLoader|ResourceSaver|ProjectSettings|Engine|OS|Input)\b")
CORE_SCENE_TYPES = re.compile(r"\b(?:Node|Node2D|Node3D|SceneTree|PackedScene|NodePath|Control|CanvasLayer)\b")
CORE_NODE_LOOKUP = re.compile(r"\b(?:get_node(?:_or_null)?|has_node|find_child(?:ren)?|get_parent|get_children)\s*\(")
UI_IMPORTS = {"src/ui/UIPalette.gd", "src/ui/UIStyleFactory.gd", "src/ui/UiMenuFocus.gd"}


def progression_violations(relative: str, line: str, classes: dict[str, str], autoloads: set[str]) -> list[str]:
    core = relative.startswith((DOMAIN, APPLICATION))
    is_ui = relative.startswith(UI)
    if not core and not is_ui and not relative.startswith(INTEGRATION):
        return []
    source = TOKENS.sub(lambda token: "" if token[0].startswith("#") else token[0], line)
    symbols = TOKENS.sub("", line)
    reasons = []
    if PRIVATE_LOOKUP.search(source) or PRIVATE_HOST.search(symbols):
        reasons.append("progression must use public host ports, not private state")
    if core or is_ui:
        if TREE_DISCOVERY.search(symbols) or ENGINE_IO.search(symbols) or re.search(r'["\'](?:user://|/root(?:/|["\']))', source):
            reasons.append("progression rules/presentation cannot access host trees, persistence or engine globals")
        names = set(re.findall(r"\b\w+\b", symbols))
        if names & autoloads:
            reasons.append("inject ports; do not reference an Autoload")
        for name in sorted(names & classes.keys()):
            location = classes[name]
            if core:
                allowed = location.startswith(DOMAIN) or location == relative
            else:
                allowed = location.startswith((UI, "src/i18n/")) or location in UI_IMPORTS
            if not allowed:
                reasons.append(f"progression layer cannot depend on {name} ({location})")
        if core and (CORE_SCENE_TYPES.search(symbols) or CORE_NODE_LOOKUP.search(symbols)):
            reasons.append("progression domain/application cannot use scene types or node lookup")
        for resource in RESOURCE.findall(source):
            path = PurePosixPath(resource.removeprefix("res://"))
            location = path.as_posix()
            allowed = location.startswith(DOMAIN) and path.suffix == ".gd" if core else (
                location.startswith((UI, "src/i18n/", "scenes/ui/progression/", "assets/art/ui/")) or location in UI_IMPORTS
            )
            if not allowed or ".." in path.parts or "\\" in location:
                reasons.append(f"out-of-layer progression resource: {resource}")
    return reasons


def read_autoloads(root: Path) -> set[str]:
    section = ""
    result: set[str] = set()
    for line in (root / "project.godot").read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if line.startswith("[") and line.endswith("]"):
            section = line[1:-1]
        elif section == "autoload":
            match = re.match(r"(\w+)\s*=", line)
            if match:
                result.add(match[1])
    return result


def check(root: Path) -> dict:
    violations: list[dict] = []
    contents = {
        path.relative_to(root).as_posix(): path.read_text(encoding="utf-8")
        for path in sorted((root / "src").rglob("*.gd"))
    }
    classes = {name: relative for relative, source in contents.items() for name in GLOBAL_CLASS.findall(source)}
    autoloads = read_autoloads(root) | {"BaseManager", "GameManager"}
    for relative, source in contents.items():
        if relative in {"src/base/BaseManager.gd", "src/vfx/VfxPool3D.gd"}:
            continue
        for line_number, line in enumerate(source.splitlines(), 1):
            if line.lstrip().startswith("#"):
                continue
            reasons = [replacement for pattern, replacement in FORBIDDEN.items() if re.search(pattern, line)]
            reasons.extend(progression_violations(relative, line, classes, autoloads))
            violations.extend({"file": relative, "line": line_number, "replacement": reason} for reason in reasons)
    return {"checked_root": "src", "violations": violations}


def self_test() -> int:
    classes = {"Dungeon3D": "src/world3d/Dungeon3D.gd", "Player3D": "src/player3d/Player3D.gd",
               "GrowthAdapter": INTEGRATION + "GrowthAdapter.gd", "TalentRules": DOMAIN + "TalentRules.gd",
               "DoNotUseGameUI": "src/ui/InventoryUI.gd", "UIStyleFactory": "src/ui/UIStyleFactory.gd"}
    autoloads = {"BaseManager", "SomeNewAutoload"}
    forbidden = (
        (DOMAIN, "BaseManager.get_profile_snapshot()"), (APPLICATION, "SomeNewAutoload.public_read()"),
        (DOMAIN, 'load("user://old.json")'), (DOMAIN, "FileAccess.get_file_as_string(path)"),
        (DOMAIN, "get_tree().root"), (DOMAIN, "extends Node"), (APPLICATION, 'get_node_or_null("World")'),
        (APPLICATION, "var player: Player3D"), (APPLICATION, "Dungeon3D.new()"),
        (APPLICATION, "GrowthAdapter.new()"), (APPLICATION, "DoNotUseGameUI.new()"),
        (APPLICATION, 'preload("res://src/progression/domain/../integration/GrowthAdapter.gd")'),
        (APPLICATION, 'preload("res://src/base/BaseManager.gd")'),
        (UI, 'get_node("/root/BaseManager")'), (UI, "BaseManager.get_profile_snapshot()"),
        (UI, 'host.call(&"_finish_run")'), (UI, 'dungeon.get("_run_id")'),
        (INTEGRATION, "profile_owner._ensure_data()"),
    )
    allowed = (
        (DOMAIN, "extends RefCounted"), (DOMAIN, "JSON.stringify(fact)"),
        (APPLICATION, 'preload("res://src/progression/domain/TalentRules.gd")'),
        (APPLICATION, "TalentRules.rank_for(profile, talent_id)"),
        (APPLICATION, "read_port.call() # BaseManager must not be referenced here"),
        (INTEGRATION, 'Callable(profile_owner, &"get_character_progression_snapshot")'),
        (UI, 'get_node("Details/Title")'), (UI, "UIStyleFactory.make_prism_bare_style()"),
    )
    mismatches = [f"missed: {line}" for prefix, line in forbidden if not progression_violations(prefix + "Probe.gd", line, classes, autoloads)]
    mismatches += [f"false positive: {line}" for prefix, line in allowed if progression_violations(prefix + "Probe.gd", line, classes, autoloads)]
    if mismatches:
        print("DOMAIN_BOUNDARY_SELF_TEST_FAILED\n" + "\n".join(mismatches))
        return 1
    print(f"DOMAIN_BOUNDARY_SELF_TEST_OK rejected={len(forbidden)} accepted={len(allowed)}")
    return 0


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args()
    if args.self_test:
        raise SystemExit(self_test())
    result = check(Path(__file__).resolve().parents[1])
    print(json.dumps(result, ensure_ascii=False, indent=2))
    raise SystemExit(1 if result["violations"] else 0)
