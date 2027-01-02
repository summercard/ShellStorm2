"""Run the Vault physics gallery with a clean user:// before Autoload."""
import argparse
import os
from pathlib import Path
import shutil
import subprocess
from uuid import uuid4

from workspace_paths import PROJECT_ROOT, work_path


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--godot", default=os.environ.get("GODOT_BIN") or shutil.which("godot"))
    parser.add_argument("--visual", action="store_true")
    parser.add_argument("--recheck", action="store_true", help="Keep the original gallery and logs intact")
    parser.add_argument("--verbose", action="store_true", help="Include Godot resource diagnostics")
    parser.add_argument("--regression", action="store_true")
    parser.add_argument("--entry", action="store_true", help="Real 97F door, loading screen and EXP00")
    parser.add_argument("--levels", action="store_true", help="Run existing 00/01 and economy checks")
    args = parser.parse_args()
    if not args.godot:
        parser.error("Specify --godot <Godot 4.7 console binary>")
    qa = work_path("verification/2026-12-28_exp00_reactive/components/log").parent
    if args.recheck:
        qa = qa / "recheck"
    scenes = [] if args.entry or args.levels else ["reactive_vault_props"]
    if args.entry:
        scenes.append("expedition00_reactive_entry")
    if args.levels:
        scenes.extend(["expedition_level00_flow", "expedition_level01_flow", "fate_economy_service"])
    if args.regression:
        scenes.extend(["reactive_manor_props", "vfx_pool_lifecycle", "3d_melee_feedback_flow",
                       "requested_experience_upgrade_flow"])
    failed = []
    for scene in scenes:
        entry = scene == "expedition00_reactive_entry"
        prefix = "shellstorm-f97-" if entry else scene + "_"
        run = qa / (prefix + uuid4().hex[:12])
        profile = run if entry else run / "userdata"
        profile.mkdir(parents=True)
        env = dict(os.environ, APPDATA=str(profile), LOCALAPPDATA=str(profile),
                   XDG_DATA_HOME=str(profile), REACTIVE_PROP_QA_DIR=str(run), VAULT_QA=str(qa))
        flags = ["--resolution", "1152x648", "--disable-vsync"] if args.visual or entry else ["--headless"]
        extra = []
        if entry or scene == "expedition_level00_flow":
            env["SS_EXP00_EXPECT_USER_DIR"] = str(profile / "Godot/app_userdata/弹壳风暴2")
        if entry:
            extra = ["--", "--floor97-entry-flow"]
        if scene == "reactive_vault_props":
            flags.extend(["--fixed-fps", "60"])
        if args.verbose:
            flags.append("--verbose")
        log = qa / (run.name + ".log")
        print(log, flush=True)
        with log.open("wb") as file:
            result = subprocess.run([args.godot, "--path", str(PROJECT_ROOT), *flags,
                                     "--quit-after", "24000" if entry else "9500",
                                     f"res://tests/verification/verify_{scene}.tscn", *extra],
                                    cwd=PROJECT_ROOT, env=env, stdout=file,
                                    stderr=subprocess.STDOUT, timeout=900 if entry else 480)
        text = log.read_text(encoding="utf-8", errors="replace")
        errors = [line for line in text.splitlines() if "ERROR:" in line]
        print(scene, "exit", result.returncode, "errors", len(errors), *errors[:4], text[-380:], flush=True)
        if (result.returncode or errors or (entry and "F97_ENTRY_FLOW_OK" not in text) or
                (scene == "reactive_vault_props" and "VAULT_DONE" not in text)):
            failed.append(scene)
    if failed:
        raise SystemExit("Failed: " + ", ".join(failed))


if __name__ == "__main__":
    main()
