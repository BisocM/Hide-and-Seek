#!/usr/bin/env python3
"""Master verification runner — executes all checks in sequence.

Checks run:
  1. check_teardown.py    — Teardown API lint (deprecated, arg-order, pcall, globals, unreachable).
  2. check_project.py     — project-specific rules (layers, confinement, infrastructure).
  3. check_annotations.py — type hints + doc summaries on all functions.
  4. check_line_limits.py — max 1000 lines per file.
  5. teardown_pp.py       — preprocessor flatten (validates #include chain resolves).
  6. check_luals.py       — lua-language-server --check (zero warnings required).

Exits non-zero if any check fails.
"""
from __future__ import annotations

import os
import subprocess
import sys


def _run(label: str, cmd: list[str], cwd: str) -> bool:
	"""Run a subprocess and return True if it succeeded."""
	print(f"\n{'=' * 60}")
	print(f"  {label}")
	print(f"{'=' * 60}\n")

	result = subprocess.run(cmd, cwd=cwd)
	return result.returncode == 0


def main() -> int:
	project_root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
	scripts_dir = os.path.join(project_root, "scripts")
	python = sys.executable

	checks = [
		("Teardown API Lint (deprecated, arg-order, pcall, globals)", [python, os.path.join(scripts_dir, "check_teardown.py")]),
		("Project Rules (layers, confinement, infrastructure)", [python, os.path.join(scripts_dir, "check_project.py")]),
		("Annotation Check (type hints + summaries)", [python, os.path.join(scripts_dir, "check_annotations.py")]),
		("Line Limit Check (max 1000 lines)", [python, os.path.join(scripts_dir, "check_line_limits.py")]),
		("Preprocessor Flatten (include chain)", [
			python,
			os.path.join(scripts_dir, "teardown_pp.py"),
			os.path.join("hs", "main.lua"),
			"-o",
			os.path.join(project_root, ".build", "hs_flat.lua"),
		]),
		("LuaLS Diagnostics (zero warnings)", [python, os.path.join(scripts_dir, "check_luals.py")]),
	]

	# Ensure .build directory exists for preprocessor output.
	os.makedirs(os.path.join(project_root, ".build"), exist_ok=True)

	results = []
	for label, cmd in checks:
		passed = _run(label, cmd, cwd=project_root)
		results.append((label, passed))

	print(f"\n{'=' * 60}")
	print("  SUMMARY")
	print(f"{'=' * 60}\n")

	all_passed = True
	for label, passed in results:
		status = "PASS" if passed else "FAIL"
		icon = "+" if passed else "!"
		print(f"  [{icon}] {status}: {label}")
		if not passed:
			all_passed = False

	print()
	if all_passed:
		print("All checks passed.")
		return 0
	else:
		print("Some checks failed. Fix the issues above and re-run.")
		return 1


if __name__ == "__main__":
	raise SystemExit(main())
