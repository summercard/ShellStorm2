"""Read-only delivery checks. Run from any directory with the project's Python."""
import os
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
CHECKS = (
    ("check_room_contracts.py",),
    ("check_domain_boundaries.py",),
    ("check_level_decoupling.py",),
    ("check_documentation_contracts.py",),
    ("check_feature_traceability.py",),
    ("check_verification_registry.py",),
    ("check_classname_unique.py", "--strict", "--quiet"),
    ("sync_runtime_design_data.py", "--check"),
    ("check_export_runtime_refs.py",),
    ("check_shared_palette_uid_binding.py",),
    ("check_asset_registry.py", "--scope", "full"),
)


def main():
    failures = []
    for script, *args in CHECKS:
        result = subprocess.run(
            [sys.executable, str(ROOT / "scripts" / script), *args],
            cwd=ROOT, capture_output=True, encoding="utf-8", errors="replace",
            env=dict(os.environ, PYTHONIOENCODING="utf-8"),
        )
        print(f"{script} exit={result.returncode}", flush=True)
        if result.returncode:
            failures.append(script)
            print(result.stdout, result.stderr, file=sys.stderr)
    if failures:
        print("PRODUCTION_FAILED", *failures, file=sys.stderr)
        return 1
    print("PRODUCTION_OK", len(CHECKS))
    return 0


if __name__ == "__main__":
    sys.exit(main())
