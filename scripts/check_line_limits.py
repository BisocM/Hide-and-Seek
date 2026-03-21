#!/usr/bin/env python3
"""Enforce maximum line count per Lua file (default: 1000 lines)."""
from __future__ import annotations

import os
import sys

MAX_LINES = 1000


def main() -> int:
	project_root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
	hs_root = os.path.join(project_root, "hs")

	if not os.path.isdir(hs_root):
		print("[check_line_limits] error: hs/ not found", file=sys.stderr)
		return 2

	violations = []
	for dirpath, _, filenames in os.walk(hs_root):
		for fname in filenames:
			if not fname.endswith(".lua"):
				continue
			fpath = os.path.join(dirpath, fname)
			with open(fpath, "r", encoding="utf-8", errors="replace") as f:
				count = sum(1 for _ in f)
			if count > MAX_LINES:
				rel = os.path.relpath(fpath, project_root).replace("\\", "/")
				violations.append((rel, count))

	# Also check main.lua.
	main_lua = os.path.join(project_root, "hs", "main.lua")
	if os.path.isfile(main_lua):
		with open(main_lua, "r", encoding="utf-8", errors="replace") as f:
			count = sum(1 for _ in f)
		if count > MAX_LINES:
			violations.append(("hs/main.lua", count))

	if not violations:
		print(f"[check_line_limits] PASS — all files under {MAX_LINES} lines.")
		return 0

	print(f"[check_line_limits] FAIL — {len(violations)} file(s) exceed {MAX_LINES} lines:\n")
	for rel, count in violations:
		print(f"  {rel}: {count} lines")
	print()
	return 1


if __name__ == "__main__":
	raise SystemExit(main())
