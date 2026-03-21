#!/usr/bin/env python3
"""Teardown #include/#version preprocessor — flattens includes into a single file."""
from __future__ import annotations

import argparse
import os
import re
import sys
from dataclasses import dataclass


INCLUDE_RE = re.compile(r'^#include\s+"([^"]+)"\s*$')
VERSION_RE = re.compile(r"^#version\s+\d+\s*$")

# Teardown SDK includes that live in the engine, not the mod directory.
# These are resolved by the engine at runtime and should be skipped.
ENGINE_INCLUDE_PREFIXES = ("script/",)


@dataclass
class Options:
	root_dir: str
	mark_files: bool


def _read_text(path: str) -> str:
	with open(path, "r", encoding="utf-8", errors="replace") as f:
		return f.read()


def _write_text(path: str, text: str) -> None:
	parent = os.path.dirname(path)
	if parent:
		os.makedirs(parent, exist_ok=True)
	with open(path, "w", encoding="utf-8", newline="\n") as f:
		f.write(text)


def _rel(path: str, root_dir: str) -> str:
	try:
		return os.path.relpath(path, root_dir)
	except Exception:
		return path


def _expand(
	path: str,
	opts: Options,
	out_lines: list[str],
	stack: list[str],
) -> None:
	norm = os.path.normpath(os.path.abspath(path))
	if norm in stack:
		cycle = " -> ".join([_rel(p, opts.root_dir) for p in (stack + [norm])])
		raise RuntimeError(f"include cycle detected: {cycle}")

	stack.append(norm)

	if not os.path.exists(norm):
		raise FileNotFoundError(f"include file not found: {_rel(norm, opts.root_dir)}")

	text = _read_text(norm)
	lines = text.splitlines(True)

	if opts.mark_files:
		out_lines.append(f"--#BEGIN {_rel(norm, opts.root_dir)}\n")

	for raw in lines:
		line = raw.rstrip("\r\n")
		if VERSION_RE.match(line):
			continue

		m = INCLUDE_RE.match(line)
		if m:
			rel_inc = m.group(1)
			# Skip Teardown engine includes — they are resolved at runtime.
			if any(rel_inc.startswith(p) for p in ENGINE_INCLUDE_PREFIXES):
				out_lines.append(f"-- [teardown_pp] engine include skipped: {rel_inc}\n")
				continue
			inc_path = os.path.normpath(os.path.join(os.path.dirname(norm), rel_inc))
			_expand(inc_path, opts, out_lines, stack)
			continue

		out_lines.append(raw.replace("\r\n", "\n"))

	if opts.mark_files:
		out_lines.append(f"\n--#END {_rel(norm, opts.root_dir)}\n")

	stack.pop()


def preprocess(entry: str, opts: Options) -> str:
	out_lines: list[str] = []
	_expand(entry, opts, out_lines, [])
	return "".join(out_lines)


def main(argv: list[str]) -> int:
	ap = argparse.ArgumentParser(
		description="Teardown #include/#version preprocessor (flatten includes)."
	)
	ap.add_argument("entry", help="Entry Lua file (e.g., hs/main.lua)")
	ap.add_argument("-o", "--out", required=True, help="Output path for flattened Lua")
	ap.add_argument(
		"--no-mark-files",
		action="store_true",
		help="Do not emit --#BEGIN/--#END markers",
	)
	args = ap.parse_args(argv[1:])

	entry = os.path.normpath(args.entry)
	root_dir = os.path.normpath(os.getcwd())
	opts = Options(root_dir=root_dir, mark_files=(not args.no_mark_files))

	try:
		flat = preprocess(entry, opts)
	except Exception as e:
		print(f"[teardown_pp] error: {e}", file=sys.stderr)
		return 2

	_write_text(args.out, flat)
	return 0


if __name__ == "__main__":
	raise SystemExit(main(sys.argv))
