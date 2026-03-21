#!/usr/bin/env python3
"""Enforce type-hint annotations and doc summaries on Lua functions.

Rules:
  - Every function must have --- @param for each parameter.
  - Every function must have --- @return for its return value(s).
  - Every PUBLIC function (not local, not _prefixed) must also have --- @summary.

Scans raw .lua files (not flattened) for accurate file:line reporting.
Exits non-zero if any violations are found.
"""
from __future__ import annotations

import os
import re
import sys
from dataclasses import dataclass, field

# Matches a function declaration line.
# Group 1: optional "local " prefix.
# Group 2: full function name (may contain dots).
# Group 3: parameter list.
FUNC_RE = re.compile(
	r"^(local\s+)?function\s+([\w.:\[\]]+)\s*\(([^)]*)\)"
)

# Matches annotation lines.
PARAM_RE = re.compile(r"^---\s*@param\s+(\w+)")
RETURN_RE = re.compile(r"^---\s*@return\s+")
SUMMARY_RE = re.compile(r"^---\s*@summary\s+")

# Lines that are just comments or blank (part of annotation block).
ANNOTATION_LINE_RE = re.compile(r"^---")
BLANK_RE = re.compile(r"^\s*$")

# Class annotation lines (not function annotations, skip these).
CLASS_FIELD_RE = re.compile(r"^---@(class|field)\s+")


@dataclass
class Violation:
	file: str
	line: int
	func_name: str
	issues: list[str] = field(default_factory=list)


def _extract_param_names(param_str: str) -> list[str]:
	"""Extract parameter names from a Lua function signature, excluding '...'."""
	params = []
	for p in param_str.split(","):
		name = p.strip()
		if name and name != "..." and name != "self":
			params.append(name)
	return params


def _is_public(is_local: bool, func_name: str) -> bool:
	"""A function is public if it is not local and its leaf name doesn't start with _."""
	if is_local:
		return False
	parts = re.split(r"[.:]", func_name)
	leaf = parts[-1] if parts else func_name
	return not leaf.startswith("_")


def _collect_annotation_block(lines: list[str], func_line_idx: int) -> list[str]:
	"""Walk backwards from function line to collect the contiguous --- annotation block."""
	block = []
	i = func_line_idx - 1
	while i >= 0:
		line = lines[i].strip()
		if ANNOTATION_LINE_RE.match(line):
			block.insert(0, line)
			i -= 1
		elif BLANK_RE.match(line):
			# Allow one blank line within annotation block.
			if i - 1 >= 0 and ANNOTATION_LINE_RE.match(lines[i - 1].strip()):
				block.insert(0, line)
				i -= 1
			else:
				break
		else:
			break
	return block


def _is_class_annotation_block(block: list[str]) -> bool:
	"""Check if the annotation block is a class/field definition, not a function."""
	for line in block:
		if CLASS_FIELD_RE.match(line):
			return True
	return False


def check_file(filepath: str) -> list[Violation]:
	"""Check a single Lua file for annotation violations."""
	violations = []

	with open(filepath, "r", encoding="utf-8", errors="replace") as f:
		lines = f.readlines()

	for idx, raw_line in enumerate(lines):
		line = raw_line.rstrip()
		m = FUNC_RE.match(line)
		if not m:
			continue

		is_local = bool(m.group(1))
		func_name = m.group(2)
		param_str = m.group(3)
		line_num = idx + 1

		param_names = _extract_param_names(param_str)
		is_pub = _is_public(is_local, func_name)

		# Collect annotation block above function.
		block = _collect_annotation_block(lines, idx)

		# Skip if this is a class annotation block, not a function.
		if _is_class_annotation_block(block):
			continue

		# Parse annotations.
		documented_params = set()
		has_return = False
		has_summary = False

		for ann_line in block:
			pm = PARAM_RE.match(ann_line)
			if pm:
				documented_params.add(pm.group(1))
			if RETURN_RE.match(ann_line):
				has_return = True
			if SUMMARY_RE.match(ann_line):
				has_summary = True

		issues = []

		# Check @param for each parameter.
		for pname in param_names:
			if pname not in documented_params:
				issues.append(f"missing --- @param {pname}")

		# Check @return.
		if not has_return:
			issues.append("missing --- @return")

		# Check @summary for public functions.
		if is_pub and not has_summary:
			issues.append("missing --- @summary (public function)")

		if issues:
			violations.append(
				Violation(file=filepath, line=line_num, func_name=func_name, issues=issues)
			)

	return violations


def find_lua_files(root: str) -> list[str]:
	"""Find all .lua files under root, excluding #include-only files."""
	results = []
	for dirpath, _, filenames in os.walk(root):
		for fname in filenames:
			if fname.endswith(".lua"):
				results.append(os.path.join(dirpath, fname))
	return sorted(results)


def main() -> int:
	root = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "hs")
	if not os.path.isdir(root):
		print(f"[check_annotations] error: hs/ directory not found at {root}", file=sys.stderr)
		return 2

	# Also check main.lua.
	main_lua = os.path.join(os.path.dirname(root), "main.lua")
	lua_files = find_lua_files(root)
	if os.path.isfile(main_lua):
		lua_files.append(main_lua)

	all_violations: list[Violation] = []
	for fpath in lua_files:
		all_violations.extend(check_file(fpath))

	if not all_violations:
		print("[check_annotations] PASS — all functions properly annotated.")
		return 0

	print(f"[check_annotations] FAIL — {len(all_violations)} violation(s) found:\n")
	for v in all_violations:
		rel = os.path.relpath(v.file)
		for issue in v.issues:
			print(f"  {rel}:{v.line}  {v.func_name}()  {issue}")
	print()
	return 1


if __name__ == "__main__":
	raise SystemExit(main())
