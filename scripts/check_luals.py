#!/usr/bin/env python3
"""Run lua-language-server --check and fail on any diagnostics.

Locates the LuaLS binary by searching (in order):
  1. LUALS_BIN environment variable.
  2. VS Code sumneko.lua extension (user extensions directory).
  3. System PATH (lua-language-server / lua-language-server.exe).

Exits non-zero if any warnings or errors are found.
"""
from __future__ import annotations

import glob
import os
import platform
import re
import shutil
import subprocess
import sys


ANSI_RE = re.compile(r"\x1b\[[0-9;]*m")
PROBLEM_RE = re.compile(r"(\d+)\s+problems?\s+found", re.IGNORECASE)


def _find_luals() -> str | None:
	# 1. Explicit env var.
	env_bin = os.environ.get("LUALS_BIN")
	if env_bin and os.path.isfile(env_bin):
		return env_bin

	# 2. VS Code extension.
	home = os.path.expanduser("~")
	is_win = platform.system() == "Windows"
	ext_dir = os.path.join(home, ".vscode", "extensions")

	if os.path.isdir(ext_dir):
		exe_name = "lua-language-server.exe" if is_win else "lua-language-server"
		# Find all sumneko.lua versions, pick the latest.
		pattern = os.path.join(ext_dir, "sumneko.lua-*", "server", "bin", exe_name)
		matches = sorted(glob.glob(pattern), reverse=True)
		if matches:
			return matches[0]

	# 3. System PATH.
	found = shutil.which("lua-language-server")
	if found:
		return found

	return None


def main() -> int:
	project_root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
	config_path = os.path.join(project_root, ".luarc.json")

	luals = _find_luals()
	if not luals:
		print("[check_luals] SKIP — lua-language-server not found.")
		print("  Install the sumneko.lua VS Code extension, or set LUALS_BIN env var.")
		return 0  # Skip gracefully, don't fail CI if not installed.

	print(f"[check_luals] using: {luals}")

	cmd = [luals, "--check", project_root]
	if os.path.isfile(config_path):
		cmd += ["--configpath", config_path]
	cmd += ["--logpath", os.path.join(project_root, ".build", "luals_log")]

	os.makedirs(os.path.join(project_root, ".build", "luals_log"), exist_ok=True)

	result = subprocess.run(cmd, capture_output=True, text=True, cwd=project_root)

	# Combine stdout + stderr, strip ANSI codes for parsing.
	output = (result.stdout or "") + (result.stderr or "")
	clean = ANSI_RE.sub("", output)

	# Print raw output (with colors if terminal supports it).
	if output.strip():
		print(output)

	# Check for "no problems found".
	if "no problems found" in clean.lower():
		print("[check_luals] PASS — zero diagnostics.")
		return 0

	# Check for problem count.
	m = PROBLEM_RE.search(clean)
	if m:
		count = int(m.group(1))
		if count > 0:
			print(f"\n[check_luals] FAIL — {count} diagnostic(s) found.")
			return 1

	# If exit code was non-zero but we couldn't parse, still fail.
	if result.returncode != 0:
		print(f"\n[check_luals] FAIL — lua-language-server exited with code {result.returncode}.")
		return 1

	print("[check_luals] PASS — zero diagnostics.")
	return 0


if __name__ == "__main__":
	raise SystemExit(main())
