#!/usr/bin/env python3
"""Run the same progression probe in a minimal Godot project with no Autoloads."""
from __future__ import annotations

import argparse
import os
import re
import shutil
import subprocess
import sys
import uuid
from pathlib import Path

from workspace_paths import PROJECT_ROOT, work_path

SCENE = "tests/verification/verify_progression_domain"


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default=os.environ.get("GODOT_BIN", "godot"))
    args = parser.parse_args()
    engine = shutil.which(args.godot)
    if engine is None:
        parser.error("Godot not found. Supply --godot or set GODOT_BIN.")
    engine = str(Path(engine).resolve())

    name = "ShellStorm2Verification_progression_" + uuid.uuid4().hex[:12]
    project = work_path(f"verification/progression_domain/{name}/project/project.godot").parent
    for relative in ("src/progression/domain", "src/progression/application"):
        shutil.copytree(PROJECT_ROOT / relative, project / relative)
    bridge = "src/progression/integration/ProgressionRuntimeBridge3D.gd"
    for relative in (f"{SCENE}.gd", f"{SCENE}.tscn", bridge, "docs/v0.1/design/talent_hex_mesh.json",
                     "data/progression/character_catalog.json"):
        dest = project / relative
        dest.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(PROJECT_ROOT / relative, dest)
    (project / "project.godot").write_text(
        'config_version=5\n\n[application]\nconfig/name="Progression domain QA"\n'
        f'config/use_custom_user_dir=true\nconfig/custom_user_dir_name="{name}"\n'
        '\n[rendering]\nrenderer/rendering_method="gl_compatibility"\n',
        encoding="utf-8",
    )
    env = os.environ.copy()
    for variable in ("APPDATA", "LOCALAPPDATA", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME"):
        folder = project.parent / variable.lower()
        folder.mkdir()
        env[variable] = str(folder)
    env["SHELLSTORM_VERIFICATION_USER_DIR_NAME"] = name
    print(f"PROGRESSION_QA_DIR {project.parent}", flush=True)

    # Editor import registers classes but does not necessarily compile a scene's
    # script dependencies. Check those before starting the timed scene probe.
    for stage, extra in (("import", ["--import"]),
                         ("compile", ["--check-only", "--script", f"res://{SCENE}.gd"]),
                         ("scene", [f"res://{SCENE}.tscn"])):
        log = project.parent / f"{stage}.log"
        command = [engine, "--headless", "--path", str(project), *extra]
        with log.open("wb") as stream:
            try:
                code = subprocess.run(command, cwd=project, env=env, stdout=stream,
                                      stderr=subprocess.STDOUT, timeout=90).returncode
            except subprocess.TimeoutExpired:
                code = 124
        lines = log.read_text(encoding="utf-8", errors="replace").splitlines()
        errors = [line for line in lines if re.search(r"(^|\s)ERROR:|Parse Error:", line)]
        marker = next((line for line in lines if line.startswith("PROGRESSION_DOMAIN_OK:")), "")
        if code != 0 or errors or (stage == "scene" and not marker):
            print(f"PROGRESSION_QA_FAILED stage={stage}, exit={code}, log={log}", file=sys.stderr)
            for line in errors[:12]:
                print(line, file=sys.stderr)
            return code or 1
        if marker:
            print(marker)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
