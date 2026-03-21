#!/usr/bin/env python3
"""Project-specific rule enforcement — driven entirely by project_rules.json.

All project-specific checks (layer boundaries, symbol confinement, required
infrastructure, forbidden patterns, RPC endpoints) are declarative and live
in scripts/project_rules.json.  This script has ZERO hardcoded project knowledge.

To adapt for a different Teardown mod: edit project_rules.json only.
Exits non-zero on any violation.
"""
from __future__ import annotations

import json
import os
import re
import sys


# ── Utilities ─────────────────────────────────────────────────────────

def _find_lua(root: str) -> list[str]:
	result = []
	for dirpath, _, filenames in os.walk(root):
		base = os.path.basename(dirpath)
		if base.startswith("."):
			continue
		for f in filenames:
			if f.endswith(".lua"):
				result.append(os.path.join(dirpath, f))
	return sorted(result)


def _search(files: list[str], pattern: str) -> list[tuple[str, int, str]]:
	rx = re.compile(pattern)
	matches = []
	for fpath in files:
		with open(fpath, "r", encoding="utf-8", errors="replace") as f:
			for i, line in enumerate(f, 1):
				stripped = line.strip()
				if stripped.startswith("--"):
					continue
				if rx.search(line):
					matches.append((fpath, i, line.rstrip()))
	return matches


def _file_contains(filepath: str, pattern: str) -> bool:
	rx = re.compile(pattern)
	if not os.path.isfile(filepath):
		return False
	with open(filepath, "r", encoding="utf-8", errors="replace") as f:
		for line in f:
			if rx.search(line):
				return True
	return False


def _rel(path: str, root: str) -> str:
	return os.path.relpath(path, root).replace("\\", "/")


# ── Main ──────────────────────────────────────────────────────────────

def main() -> int:
	project_root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
	scripts_dir = os.path.dirname(os.path.abspath(__file__))

	# Load project rules.
	rules_path = os.path.join(scripts_dir, "project_rules.json")
	if not os.path.isfile(rules_path):
		print("[check_project] SKIP — no project_rules.json found.")
		return 0

	with open(rules_path, "r", encoding="utf-8") as f:
		try:
			rules = json.load(f)
		except Exception as e:
			print(f"[check_project] error: invalid project_rules.json: {e}", file=sys.stderr)
			return 2

	src_root_name = rules.get("src_root", "hs")
	src_root = os.path.join(project_root, src_root_name)

	if not os.path.isdir(src_root):
		print(f"[check_project] error: {src_root_name}/ not found", file=sys.stderr)
		return 2

	all_files = _find_lua(src_root)

	failures: list[str] = []

	def fail(label: str, matches: list[tuple[str, int, str]]) -> None:
		for fpath, line_num, text in matches:
			failures.append(f"  {_rel(fpath, project_root)}:{line_num}  {text.strip()}")
		if matches:
			failures.insert(len(failures) - len(matches), f"[FAIL] {label}")

	def fail_msg(label: str, msg: str) -> None:
		failures.append(f"[FAIL] {label}")
		failures.append(f"  {msg}")

	def ok(label: str) -> None:
		print(f"[PASS] {label}")

	# ── Layer boundaries ──────────────────────────────────────────
	for boundary in rules.get("layer_boundaries", []):
		layer_dir = os.path.join(src_root, boundary["dir"])
		label = boundary.get("label", f"Layer boundary: {boundary['dir']}")
		if not os.path.isdir(layer_dir):
			continue
		layer_files = _find_lua(layer_dir)
		combined_pattern = "|".join(boundary.get("deny_patterns", []))
		if not combined_pattern:
			continue
		hits = _search(layer_files, combined_pattern)
		if hits:
			fail(label, hits)
		else:
			ok(label)

	# ── Symbol confinement ────────────────────────────────────────
	for conf in rules.get("symbol_confinement", []):
		pattern = conf["pattern"]
		label = conf.get("label", f"Symbol confinement: {pattern}")
		allowed = {
			os.path.normpath(os.path.join(src_root, f))
			for f in conf.get("allowed_files", [])
		}
		hits = _search(all_files, pattern)
		bad = [(f, l, t) for f, l, t in hits if os.path.normpath(f) not in allowed]
		if bad:
			fail(label, bad)
		else:
			ok(label)

	# ── Required patterns ─────────────────────────────────────────
	for req in rules.get("required_patterns", []):
		filepath = os.path.join(src_root, req["file"])
		label = req.get("label", f"Required: {req['pattern']} in {req['file']}")
		if _file_contains(filepath, req["pattern"]):
			ok(label)
		else:
			fail_msg(label, f"Pattern not found in {_rel(filepath, project_root)}")

	# ── Forbidden patterns ────────────────────────────────────────
	for forbid in rules.get("forbidden_patterns", []):
		pattern = forbid["pattern"]
		label = forbid.get("label", f"Forbidden: {pattern}")
		hits = _search(all_files, pattern)
		if hits:
			fail(label, hits)
		else:
			ok(label)

	# ── RPC endpoints ─────────────────────────────────────────────
	rpc = rules.get("rpc_endpoints")
	if rpc:
		label = rpc.get("label", "RPC endpoints")
		pattern = rpc["pattern"]
		allowed_file = os.path.normpath(os.path.join(src_root, rpc["allowed_file"]))
		allowed_names = set(rpc.get("allowed_names", []))

		hits = _search(all_files, pattern)
		bad = []
		for f, l, t in hits:
			if os.path.normpath(f) != allowed_file:
				bad.append((f, l, t))
			elif allowed_names and not any(ep in t for ep in allowed_names):
				bad.append((f, l, t))
		if bad:
			fail(label, bad)
		else:
			ok(label)

	# ── Summary ───────────────────────────────────────────────────
	if failures:
		print()
		for line in failures:
			print(line, file=sys.stderr)
		fail_count = len([f for f in failures if f.startswith("[FAIL]")])
		print(f"\n[check_project] FAIL — {fail_count} rule(s) violated.")
		return 1

	print(f"\n[check_project] PASS — all project rules satisfied.")
	return 0


if __name__ == "__main__":
	raise SystemExit(main())
