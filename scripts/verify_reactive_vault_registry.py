"""Cross-check EXP00 runtime facility bindings against the original meshes and split ledgers."""
import argparse
import hashlib
import json
import re

from openpyxl import load_workbook

from ledger_registry import LedgerIndex
from workspace_paths import PROJECT_ROOT as ROOT, work_path


def read(path):
    return (ROOT / path).read_text(encoding="utf-8")


def sha(path):
    return hashlib.sha256((ROOT / path.removeprefix("res://")).read_bytes()).hexdigest()


def check(evidence=False):
    index = LedgerIndex.load(ROOT)
    rows = {}
    for key in ("scenes", "vfx", "audio"):
        book = load_workbook(index.domain_for_key(key).path, read_only=True)
        rows[key] = {r[0]: r for r in book[index.asset_sheet].values if r[0]}
        if key == "vfx":
            pages = {r[1]: r for r in book["3D-特效"].values if r[1]}
        book.close()

    source = "art_source/environments/tower_zones/expedition/source/vault/v001/component_packages"
    layouts = ROOT / "assets/art/environments/tower_zones/expedition/runtime/room_instances/expedition_01"
    plan = json.loads(read("data/level_plans/expedition_00/level_plan.json"))["furnishing"]["reactive_vault"]
    active = {room: (layouts / f"f00_{room}_static_layout.tscn").read_text(encoding="utf-8")
              for room in plan["rooms"]}
    counts, sounds, effects, registered = {}, set(), set(), {}
    for slug in ("locker_bank", "cargo_rack", "data_core", "robot_arm"):
        data = json.loads(read(f"{source}/{slug}/asset_manifest.json"))
        binding = data["runtime_interaction"]
        asset = data["asset_id"]
        row = rows["scenes"][asset]
        assert (row[12], row[14], row[15]) == (data["runtime_version"], data["runtime_scene"].removeprefix("res://"),
                                                data["source_blend"]), asset
        for filename, checksum in (("source_blend", "source_sha256"), ("optimized_blend", "optimized_sha256"),
                                   ("runtime_glb", "runtime_glb_sha256"), ("runtime_scene", "prefab_sha256")):
            assert sha(data[filename]) == data[checksum], data[filename]
        instances = {room: re.findall(rf'metadata/authored_instance_id = "({room}_Vault_\d+_{slug})"', text)
                     for room, text in active.items()}
        assert binding["instance_count_by_room"] == {k: len(v) for k, v in instances.items() if v}, slug
        counts[slug] = sum(map(len, instances.values()))
        if slug == "data_core":
            matrix = binding["profile_overrides"]["server_matrix_rack"]
            assert matrix["instances"] == plan["matrix_instances"] and not matrix["burst"]
            assert set(matrix["instances"]) <= set(instances["room_04"])
            counts["server_matrix_rack"] = len(matrix["instances"])
            counts[slug] -= counts["server_matrix_rack"]
        caller = read(binding["owner"])
        for event in binding["audio_events"]:
            assert f'"{event}"' in caller, event
            sounds.add(event)
        effects.update(binding["vfx"])
        registered[asset] = row

    pool = read("src/vfx/VfxPool3D.gd")
    for asset in effects:
        row = rows["vfx"][asset]
        page = pages[asset]
        assert (row[23], row[14], row[12]) == (page[0], page[3], page[15]), asset
        assert f'"{asset}"' in pool and f'"res://{row[14]}"' in pool, asset
        registered[asset] = row
    for event in sounds:
        variants = {a: r for a, r in rows["audio"].items() if r[9] == event}
        assert len(variants) == 3, event
        registered.update(variants)
    for asset, row in registered.items():
        assert row[19] == sha(row[14]), asset
    burst = json.loads(read("art_source/vfx/vault_burst/v001/asset_manifest.json"))
    assert rows["vfx"][burst["asset_id"]][14] == burst["prefab"]
    for key in ("prefab", "script", "shader"):
        assert burst["sha256"][burst[key]] == sha(burst[key]), key
    result = {"instances": counts, "asset_hashes": {a: r[19] for a, r in sorted(registered.items())},
              "audio_events": sorted(sounds), "effects": sorted(effects)}
    if evidence:
        target = work_path("verification/2026-12-28_exp00_reactive/registry/bindings.json")
        target.write_text(json.dumps(result, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print("VAULT_REGISTRY_OK", len(registered), counts)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--evidence", action="store_true")
    check(parser.parse_args().evidence)
