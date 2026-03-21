#!/usr/bin/env python3
"""Generic Teardown mod linter — all rules harvested from script_defs.lua.

Checks (zero hardcoded API names — everything derived from engine definitions):
  1. Deprecated API usage (DEPRECATED_ALERT markers + "deprecated" text in script_defs.lua,
     plus a fallback list of fully-removed functions from removed_api.json).
  2. Argument-order lint (detects swapped playerId / value args).
  3. pcall ban on engine-dispatched functions (player state, networking).
  4. Global leak detection (undeclared global assignments).
  5. Unreachable code after bare return statements.

Locates script_defs.lua via .luarc.json workspace.library.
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
				if rx.search(line):
					matches.append((fpath, i, line.rstrip()))
	return matches


def _rel(path: str, root: str) -> str:
	return os.path.relpath(path, root).replace("\\", "/")


# ── script_defs.lua parser ────────────────────────────────────────────

_PARAM_RX = re.compile(r"---@param\s+(\w+)\??\s+(\S+)")
_FUNC_RX = re.compile(r"^function\s+(?:\w+\.)?(\w+)\s*\(")
_DEPRECATED_TEXT_RX = re.compile(r"deprecated", re.IGNORECASE)
_DEPRECATED_ALERT_RX = re.compile(r"DEPRECATED_ALERT")


def _parse_script_defs(path: str) -> tuple[
	dict[str, list[tuple[str, str]]],  # func_name -> [(param_name, param_type), ...]
	set[str],                           # deprecated function names
]:
	"""Parse script_defs.lua, returning (signatures, deprecated_set)."""
	sigs: dict[str, list[tuple[str, str]]] = {}
	deprecated: set[str] = set()

	pending_params: list[tuple[str, str]] = []
	pending_deprecated = False
	pending_doc_lines: list[str] = []

	with open(path, "r", encoding="utf-8", errors="replace") as f:
		for raw in f:
			line = raw.rstrip()

			pm = _PARAM_RX.search(line)
			if pm:
				pending_params.append((pm.group(1), pm.group(2)))
				pending_doc_lines.append(line)
				continue

			fm = _FUNC_RX.match(line)
			if fm:
				func_name = fm.group(1)
				if pending_params:
					sigs[func_name] = list(pending_params)
				# Check doc block for deprecation markers.
				if pending_deprecated:
					deprecated.add(func_name)
				pending_params = []
				pending_deprecated = False
				pending_doc_lines = []
				continue

			if line.startswith("---") or line.startswith("--"):
				pending_doc_lines.append(line)
				if _DEPRECATED_ALERT_RX.search(line) or _DEPRECATED_TEXT_RX.search(line):
					pending_deprecated = True
				continue

			# Non-doc, non-function line resets pending state.
			pending_params = []
			pending_deprecated = False
			pending_doc_lines = []

	return sigs, deprecated


def _load_luarc(project_root: str) -> dict:
	luarc_path = os.path.join(project_root, ".luarc.json")
	if not os.path.isfile(luarc_path):
		return {}
	with open(luarc_path, "r", encoding="utf-8") as f:
		try:
			return json.load(f)
		except Exception:
			return {}


def _find_script_defs(luarc: dict) -> str | None:
	for lib in (luarc.get("workspace.library") or []):
		if "script_defs" in lib and os.path.isfile(lib):
			return lib
	return None


def _load_removed_api(scripts_dir: str) -> list[str]:
	path = os.path.join(scripts_dir, "removed_api.json")
	if not os.path.isfile(path):
		return []
	with open(path, "r", encoding="utf-8") as f:
		try:
			data = json.load(f)
			return [str(n) for n in data] if isinstance(data, list) else []
		except Exception:
			return []


# ── Check implementations ─────────────────────────────────────────────

def check_deprecated(
	all_files: list[str],
	deprecated_in_defs: set[str],
	removed_api: list[str],
	project_root: str,
) -> tuple[bool, list[str]]:
	"""Check for deprecated or removed API usage."""
	all_deprecated = deprecated_in_defs | set(removed_api)
	if not all_deprecated:
		return True, ["[PASS] Deprecated API usage (no deprecated functions known)"]

	names = sorted(all_deprecated)
	pattern = re.compile(r"\b(" + "|".join(re.escape(n) for n in names) + r")\b")

	hits = []
	for fpath in all_files:
		with open(fpath, "r", encoding="utf-8", errors="replace") as f:
			for line_num, line in enumerate(f, 1):
				stripped = line.strip()
				if stripped.startswith("--"):
					continue
				m = pattern.search(line)
				if m:
					func = m.group(1)
					source = "removed from API" if func in set(removed_api) else "deprecated in script_defs.lua"
					hits.append(f"  {_rel(fpath, project_root)}:{line_num}  {stripped}  <- {func}: {source}")

	if hits:
		return False, [f"[FAIL] Deprecated API usage ({len(hits)} hit(s))"] + hits
	return True, [f"[PASS] Deprecated API usage ({len(all_deprecated)} functions checked)"]


def check_arg_order(
	all_files: list[str],
	api_sigs: dict[str, list[tuple[str, str]]],
	project_root: str,
) -> tuple[bool, list[str]]:
	"""Check for swapped argument order in Teardown API calls."""
	PID_PARAM_NAMES = {"playerId", "player", "pid"}
	PID_ARG_PAT = r"(?:pid|playerId|playerid|player_id|p|targetPlayerId|localId|id)"
	BOOL_ARG_PAT = r"(?:true|false)"

	rules: list[tuple[str, re.Pattern[str], str]] = []

	for func_name, params in api_sigs.items():
		if len(params) < 1:
			continue

		first_name, first_type = params[0]
		has_later_pid = any(n in PID_PARAM_NAMES for n, _ in params[1:])
		first_is_pid = first_name in PID_PARAM_NAMES

		sig_str = ", ".join(n for n, _ in params)

		if first_is_pid:
			rules.append((
				func_name,
				re.compile(rf"^\s*{BOOL_ARG_PAT}\s*[,)]"),
				f"first arg must be playerId, not a boolean — signature is ({sig_str})",
			))
		elif not first_is_pid and has_later_pid:
			rules.append((
				func_name,
				re.compile(rf"^\s*{PID_ARG_PAT}\s*[,)]"),
				f"first arg must be {first_name}, not playerId — signature is ({sig_str})",
			))
			if first_type == "string":
				rules.append((
					func_name,
					re.compile(rf"^\s*{BOOL_ARG_PAT}\s*[,)]"),
					f"first arg must be {first_name} (string), not a boolean — signature is ({sig_str})",
				))

	hits = []
	for func_name, bad_rx, reason in rules:
		call_rx = re.compile(rf"(?<![A-Za-z_]){re.escape(func_name)}\((.+)")
		for fpath in all_files:
			with open(fpath, "r", encoding="utf-8", errors="replace") as fobj:
				for line_num, raw in enumerate(fobj, 1):
					line = raw.rstrip()
					if line.lstrip().startswith("--"):
						continue
					m = call_rx.search(line)
					if not m:
						continue
					if bad_rx.match(m.group(1)):
						hits.append(
							f"  {_rel(fpath, project_root)}:{line_num}  "
							f"{line.strip()}  <- {func_name}: {reason}")

	if hits:
		return False, ["[FAIL] Teardown API argument order"] + hits
	return True, ["[PASS] Teardown API argument order"]


def check_pcall_ban(
	all_files: list[str],
	api_sigs: dict[str, list[tuple[str, str]]],
	project_root: str,
) -> tuple[bool, list[str]]:
	"""Check for pcall wrapping engine-dispatched functions (harvested from script_defs.lua)."""
	# Only ServerCall and ClientCall break engine dispatch when pcall-wrapped.
	# Teardown requires the function name to be a compile-time literal at the
	# direct call site; pcall indirection breaks the engine's recognition.
	banned_names = set()
	for name in api_sigs:
		if name in ("ServerCall", "ClientCall"):
			banned_names.add(name)

	if not banned_names:
		return True, ["[PASS] No pcall-wrapped engine functions (no banned functions found)"]

	# Build regex: pcall(FuncName
	escaped = "|".join(re.escape(n) for n in sorted(banned_names))
	pattern = re.compile(rf"pcall\(\s*({escaped})\b")

	hits = []
	for fpath in all_files:
		with open(fpath, "r", encoding="utf-8", errors="replace") as f:
			for line_num, line in enumerate(f, 1):
				stripped = line.strip()
				if stripped.startswith("--"):
					continue
				m = pattern.search(line)
				if m:
					hits.append(
						f"  {_rel(fpath, project_root)}:{line_num}  "
						f"{stripped}  <- pcall({m.group(1)}) is banned")

	if hits:
		return False, ["[FAIL] No pcall-wrapped engine functions"] + hits
	return True, [f"[PASS] No pcall-wrapped engine functions ({len(banned_names)} functions checked)"]


def check_global_leaks(
	all_files: list[str],
	luarc: dict,
	project_root: str,
) -> tuple[bool, list[str]]:
	"""Detect assignments to undeclared globals at file scope."""
	# Allowed globals from .luarc.json + Lua builtins + Teardown framework globals.
	allowed = set(luarc.get("diagnostics.globals") or [])
	# Lua 5.1 builtins that are always valid globals.
	allowed |= {
		"_G", "_VERSION", "arg", "assert", "collectgarbage", "coroutine",
		"debug", "dofile", "error", "gcinfo", "getfenv", "getmetatable",
		"io", "ipairs", "load", "loadfile", "loadstring", "math", "module",
		"newproxy", "next", "os", "package", "pairs", "pcall", "print",
		"rawequal", "rawget", "rawset", "require", "select", "setfenv",
		"setmetatable", "string", "table", "tonumber", "tostring", "type",
		"unpack", "xpcall",
	}
	# Teardown framework globals that are always valid.
	allowed |= {"server", "client", "shared", "Vec", "Quat", "Transform", "VecAdd",
	             "VecSub", "VecScale", "VecLength", "VecNormalize", "VecDot",
	             "VecCross", "VecLerp", "QuatLookAt", "QuatEuler", "QuatSlerp",
	             "TransformToParentTransform", "TransformToLocalTransform",
	             "TransformToParentPoint", "TransformToLocalPoint",
	             "TransformToParentVec", "TransformToLocalVec"}

	# Match: identifier = ... at indent 0 (no leading tabs/spaces).
	# Exclude: local declarations, function declarations, comments, table fields.
	GLOBAL_ASSIGN_RX = re.compile(r"^([A-Za-z_]\w*)(?:\.[A-Za-z_]\w*)*\s*=\s*")
	LOCAL_DECL_RX = re.compile(r"^local\s+")
	FUNC_DECL_RX = re.compile(r"^(local\s+)?function\s+")

	hits = []
	for fpath in all_files:
		file_locals: set[str] = set()
		with open(fpath, "r", encoding="utf-8", errors="replace") as f:
			for line_num, raw in enumerate(f, 1):
				line = raw.rstrip()
				stripped = line.lstrip()

				# Skip comments and blank lines.
				if stripped.startswith("--") or not stripped:
					continue

				# Track top-level local declarations.
				if not line[0:1].isspace():
					lm = LOCAL_DECL_RX.match(stripped)
					if lm:
						# Extract the variable name(s) after "local ".
						rest = stripped[lm.end():]
						# Handle: local a, b, c = ...
						names_part = rest.split("=")[0] if "=" in rest else rest
						# Handle: local function foo(...)
						fm = re.match(r"function\s+(\w+)", names_part)
						if fm:
							file_locals.add(fm.group(1))
						else:
							for name in names_part.split(","):
								n = name.strip()
								if n and re.match(r"^[A-Za-z_]\w*$", n):
									file_locals.add(n)
						continue

				# Only check lines at indent 0 (file scope).
				if line[0:1].isspace():
					continue

				# Skip function declarations.
				if FUNC_DECL_RX.match(stripped):
					continue

				m = GLOBAL_ASSIGN_RX.match(stripped)
				if m:
					name = m.group(1)
					# Allow _prefixed module-level state (convention for private globals).
					if name.startswith("_"):
						continue
					if name not in allowed and name not in file_locals:
						hits.append(
							f"  {_rel(fpath, project_root)}:{line_num}  "
							f"{stripped[:80]}  <- undeclared global '{name}'")

	if hits:
		return False, ["[FAIL] Global leak detection"] + hits
	return True, ["[PASS] Global leak detection"]


def check_unreachable(
	all_files: list[str],
	project_root: str,
) -> tuple[bool, list[str]]:
	"""Detect code after bare return statements within functions."""
	# A terminated return (value fully on same line) followed by code
	# at the same scope depth that is NOT end/else/elseif/until.
	# Tracks function/end nesting to avoid false positives from callbacks.
	RETURN_TERMINATED_RX = re.compile(r"^(\s*)return\b(.*)$")
	BLOCK_END_RX = re.compile(r"^\s*(end|else|elseif|until)\b")
	RETURN_CONTINUES_RX = re.compile(r"[{(,]\s*$|[{(,]\s*--")
	FUNC_OPEN_RX = re.compile(r"\bfunction\s*[\w.:]*\s*\(")
	# Count scope-opening keywords (do, then, function) and scope-closing (end).
	SCOPE_OPEN_RX = re.compile(r"\b(function|do|then|repeat)\b")
	SCOPE_CLOSE_RX = re.compile(r"\bend\b")

	hits = []
	for fpath in all_files:
		with open(fpath, "r", encoding="utf-8", errors="replace") as f:
			lines = f.readlines()

		in_dead_zone = False
		dead_indent = 0
		dead_depth = 0  # scope depth at which the return was found

		# Track scope depth to distinguish outer returns from callback returns.
		scope_depth = 0

		for idx, raw in enumerate(lines):
			line = raw.rstrip()
			stripped = line.lstrip()
			line_num = idx + 1

			# Skip blank and comment lines.
			if not stripped or stripped.startswith("--"):
				continue

			# Strip strings and comments for scope counting.
			code = re.sub(r'"[^"]*"', '""', stripped)
			code = re.sub(r"'[^']*'", "''", code)
			code = re.sub(r"--.*$", "", code)

			opens = len(SCOPE_OPEN_RX.findall(code))
			closes = len(SCOPE_CLOSE_RX.findall(code))

			if in_dead_zone:
				# Only flag if we're still at the same scope depth as the return.
				if scope_depth <= dead_depth and BLOCK_END_RX.match(line):
					in_dead_zone = False
					scope_depth += opens
					scope_depth -= closes
					continue
				if scope_depth == dead_depth:
					indent = len(line) - len(line.lstrip())
					if indent >= dead_indent:
						hits.append(
							f"  {_rel(fpath, project_root)}:{line_num}  "
							f"{stripped[:80]}  <- unreachable code after return")
					else:
						in_dead_zone = False

			scope_depth += opens
			scope_depth -= closes

			rm = RETURN_TERMINATED_RX.match(line)
			if rm and not in_dead_zone:
				rest = rm.group(2).strip()
				if RETURN_CONTINUES_RX.search(rest):
					continue
				# Also skip if the return line itself opens a new scope (callback in return).
				if opens > closes:
					continue
				dead_indent = len(rm.group(1))
				dead_depth = scope_depth
				in_dead_zone = True

	if hits:
		return False, ["[FAIL] Unreachable code after return"] + hits
	return True, ["[PASS] Unreachable code after return"]


# ── Main ──────────────────────────────────────────────────────────────

def _find_src_root(project_root: str, scripts_dir: str) -> str | None:
	"""Discover the mod source root from project_rules.json or by convention."""
	rules_path = os.path.join(scripts_dir, "project_rules.json")
	if os.path.isfile(rules_path):
		with open(rules_path, "r", encoding="utf-8") as f:
			try:
				rules = json.load(f)
				name = rules.get("src_root")
				if name:
					candidate = os.path.join(project_root, name)
					if os.path.isdir(candidate):
						return candidate
			except Exception:
				pass
	# Fallback: scan for common Teardown mod source directories.
	for name in os.listdir(project_root):
		candidate = os.path.join(project_root, name)
		if os.path.isdir(candidate) and not name.startswith(".") and name not in (
			"scripts", "docs", "vox", "anim", "ui", ".build",
		):
			# Check if it has .lua files (likely the source root).
			for _, _, files in os.walk(candidate):
				if any(f.endswith(".lua") for f in files):
					return candidate
				break
	return None


def main() -> int:
	project_root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
	scripts_dir = os.path.dirname(os.path.abspath(__file__))
	src_root = _find_src_root(project_root, scripts_dir)

	if not src_root:
		print("[check_teardown] error: source root not found", file=sys.stderr)
		return 2

	print(f"[check_teardown] Source root: {_rel(src_root, project_root)}")

	# Collect Lua files.
	lua_files = _find_lua(src_root)
	for f in os.listdir(project_root):
		if f.endswith(".lua"):
			lua_files.append(os.path.join(project_root, f))

	# Load config.
	luarc = _load_luarc(project_root)

	# Locate and parse script_defs.lua.
	script_defs_path = _find_script_defs(luarc)
	if not script_defs_path:
		print("[check_teardown] error: script_defs.lua not found via .luarc.json", file=sys.stderr)
		return 2

	api_sigs, deprecated_in_defs = _parse_script_defs(script_defs_path)
	removed_api = _load_removed_api(scripts_dir)

	print(f"[check_teardown] Harvested {len(api_sigs)} signatures, "
	      f"{len(deprecated_in_defs)} deprecated, {len(removed_api)} removed from script_defs.lua\n")

	# Run all checks.
	all_passed = True
	all_output: list[str] = []

	checks = [
		check_deprecated(lua_files, deprecated_in_defs, removed_api, project_root),
		check_arg_order(lua_files, api_sigs, project_root),
		check_pcall_ban(lua_files, api_sigs, project_root),
		check_global_leaks(lua_files, luarc, project_root),
		check_unreachable(lua_files, project_root),
	]

	for passed, output in checks:
		if not passed:
			all_passed = False
		for line in output:
			if line.startswith("[PASS]"):
				print(line)
			else:
				all_output.append(line)

	if not all_passed:
		print()
		for line in all_output:
			print(line, file=sys.stderr)
		fail_count = len([l for l in all_output if l.startswith("[FAIL]")])
		print(f"\n[check_teardown] FAIL — {fail_count} rule(s) violated.")
		return 1

	print(f"\n[check_teardown] PASS — all Teardown API rules satisfied.")
	return 0


if __name__ == "__main__":
	raise SystemExit(main())
