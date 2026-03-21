#!/usr/bin/env python3
"""Architecture audit — enforces layer boundaries for the Hide & Seek mod.

Checks:
  1. No Teardown API calls in domain/ layer.
  2. No render globals (Ui*, Particle*) in app/ layer.
  3. ServerCall confined to hs/core/engine.lua.
  4. shared.hs writes confined to hs/infra/snapshot_writer.lua.
  5. Only server.hs_command endpoint is defined (in server_handlers.lua).
  6. Client event ingress present (client.hs_event in client_handlers.lua).
  7. No legacy/compat RPC mentions.
  8. No direct HS.domain.* calls from presentation/ layer.
  9. Required infrastructure exists (snapshot writer, envelope validation, etc.).

Exits non-zero on any violation.
"""
from __future__ import annotations

import os
import re
import sys


def _find_lua(root: str) -> list[str]:
	result = []
	for dirpath, _, filenames in os.walk(root):
		for f in filenames:
			if f.endswith(".lua"):
				result.append(os.path.join(dirpath, f))
	return sorted(result)


def _search(files: list[str], pattern: str) -> list[tuple[str, int, str]]:
	"""Search files for regex pattern, return (file, line_num, line_text) matches."""
	rx = re.compile(pattern)
	matches = []
	for fpath in files:
		with open(fpath, "r", encoding="utf-8", errors="replace") as f:
			for i, line in enumerate(f, 1):
				if rx.search(line):
					matches.append((fpath, i, line.rstrip()))
	return matches


def _file_contains(filepath: str, pattern: str) -> bool:
	"""Check if a file contains the given regex pattern."""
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


def main() -> int:
	project_root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
	hs_root = os.path.join(project_root, "hs")

	if not os.path.isdir(hs_root):
		print("[check_architecture] error: hs/ not found", file=sys.stderr)
		return 2

	failures = []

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

	# ── Layer boundary checks ──────────────────────────────────────────

	# 1. No Teardown API calls in domain layer.
	domain_dir = os.path.join(hs_root, "domain")
	domain_files = _find_lua(domain_dir) if os.path.isdir(domain_dir) else []
	api_pattern = r"GetPlayer|SetPlayer|RespawnPlayer|DisablePlayer|ClientCall|ServerCall|QueryRaycast|GetEvent|GetTime\("
	domain_api_hits = _search(domain_files, api_pattern)
	if domain_api_hits:
		fail("No Teardown API calls in domain layer", domain_api_hits)
	else:
		ok("No Teardown API calls in domain layer")

	# 2. No render globals in app layer.
	app_dir = os.path.join(hs_root, "app")
	app_files = _find_lua(app_dir) if os.path.isdir(app_dir) else []
	render_pattern = r"Ui[A-Z]|Particle|SpawnParticle"
	render_hits = _search(app_files, render_pattern)
	if render_hits:
		fail("No render globals in app layer", render_hits)
	else:
		ok("No render globals in app layer")

	# 3. ServerCall confined to hs/core/engine.lua.
	all_hs = _find_lua(hs_root)
	call_pattern = r"ServerCall\("
	call_hits = _search(all_hs, call_pattern)
	allowed_servercall = {
		os.path.normpath(os.path.join(hs_root, "core", "engine.lua")),
	}
	bad_calls = [(f, l, t) for f, l, t in call_hits if os.path.normpath(f) not in allowed_servercall]
	if bad_calls:
		fail("ServerCall confined to hs/core/engine.lua", bad_calls)
	else:
		ok("ServerCall confined to hs/core/engine.lua")

	# 4. shared.hs writes confined to hs/infra/snapshot_writer.lua.
	shared_pattern = r"shared\.hs\s*="
	shared_hits = _search(all_hs, shared_pattern)
	allowed_shared = {
		os.path.normpath(os.path.join(hs_root, "infra", "snapshot_writer.lua")),
	}
	bad_shared = [(f, l, t) for f, l, t in shared_hits if os.path.normpath(f) not in allowed_shared]
	if bad_shared:
		fail("shared.hs writes confined to hs/infra/snapshot_writer.lua", bad_shared)
	else:
		ok("shared.hs writes confined to hs/infra/snapshot_writer.lua")

	# 5. Only server.hs_command endpoint is defined (in server_handlers.lua).
	handler_lua = os.path.normpath(
		os.path.join(hs_root, "infra", "adapters", "net", "server_handlers.lua")
	)
	endpoint_pattern = r"^function\s+server\.hs_"
	endpoint_hits = _search(all_hs, endpoint_pattern)
	allowed_endpoints = {"server.hs_command"}
	bad_endpoints = []
	for f, l, t in endpoint_hits:
		if os.path.normpath(f) != handler_lua:
			bad_endpoints.append((f, l, t))
		elif not any(ep in t for ep in allowed_endpoints):
			bad_endpoints.append((f, l, t))
	if bad_endpoints:
		fail("Only server.hs_command endpoint is defined", bad_endpoints)
	else:
		ok("Only server.hs_command endpoint is defined")

	# 6. No legacy/compat RPC mentions.
	legacy_pattern = (
		r"server\.hs_start|server\.hs_requestTag|server\.hs_useAbility|"
		r"server\.hs_triggerSuperjump|server\.hs_ability|server\.hs_timeSync|"
		r"server\.hs_updateLoadout|server\._teamsJoinTeam"
	)
	legacy_hits = _search(all_hs, legacy_pattern)
	if legacy_hits:
		fail("No legacy/compat RPC mentions", legacy_hits)
	else:
		ok("No legacy/compat RPC mentions")

	# 7. No direct HS.domain.* calls from presentation layer.
	pres_dir = os.path.join(hs_root, "presentation")
	pres_files = _find_lua(pres_dir) if os.path.isdir(pres_dir) else []
	domain_call_pattern = r"HS\.domain\."
	pres_domain_hits = _search(pres_files, domain_call_pattern)
	if pres_domain_hits:
		fail("No direct HS.domain.* calls from presentation layer", pres_domain_hits)
	else:
		ok("No direct HS.domain.* calls from presentation layer")

	# ── Required infrastructure checks ─────────────────────────────────

	# 8. Canonical server command endpoint present.
	if _file_contains(handler_lua, r"function server\.hs_command"):
		ok("Canonical server.hs_command endpoint present")
	else:
		fail_msg("Canonical server.hs_command endpoint present",
		         f"Not found in {_rel(handler_lua, project_root)}")

	# 9. Client event ingress present.
	client_handler = os.path.join(hs_root, "infra", "adapters", "net", "client_handlers.lua")
	if _file_contains(client_handler, r"function client\.hs_event"):
		ok("Client event ingress (client.hs_event) present")
	else:
		fail_msg("Client event ingress (client.hs_event) present",
		         f"Not found in {_rel(client_handler, project_root)}")

	# 10. Infra event emitter validates envelopes.
	events_lua = os.path.join(hs_root, "infra", "events.lua")
	if _file_contains(events_lua, r"validate\.eventEnvelope"):
		ok("Infra event emitter validates envelopes")
	else:
		fail_msg("Infra event emitter validates envelopes",
		         f"validate.eventEnvelope not found in {_rel(events_lua, project_root)}")

	# 11. Snapshot writer exists and writes required fields.
	snap_lua = os.path.join(hs_root, "infra", "snapshot_writer.lua")
	if _file_contains(snap_lua, r"HS\.infra\.snapshot"):
		ok("Snapshot writer exists")
	else:
		fail_msg("Snapshot writer exists",
		         f"HS.infra.snapshot not found in {_rel(snap_lua, project_root)}")

	snapshot_fields = {
		"meta": r"meta\s*=\s*\{",
		"match": r"match\s*=\s*\{",
		"players": r"players\s*=\s*\{",
		"abilities": r"abilities\s*=\s*\{",
		"settings": r"settings\s*=\s*",
		"uiHints": r"uiHints\s*=\s*\{",
	}
	for field_name, field_pattern in snapshot_fields.items():
		if _file_contains(snap_lua, field_pattern):
			ok(f"Snapshot {field_name} field written")
		else:
			fail_msg(f"Snapshot {field_name} field written",
			         f"Pattern not found in {_rel(snap_lua, project_root)}")

	# 12. Start match readiness gate present.
	cmd_reducer = os.path.join(hs_root, "domain", "reducers", "command.lua")
	if _file_contains(cmd_reducer, r"hs\.toast\.needPlayersPerTeam"):
		ok("Start match readiness gate present")
	else:
		fail_msg("Start match readiness gate present",
		         f"hs.toast.needPlayersPerTeam not found in {_rel(cmd_reducer, project_root)}")

	# 13. Seeker grace is enforced.
	tick_reducer = os.path.join(hs_root, "domain", "reducers", "tick.lua")
	if _file_contains(tick_reducer, r"seekerGraceEndsAt"):
		ok("Seeker grace is enforced")
	else:
		fail_msg("Seeker grace is enforced",
		         f"seekerGraceEndsAt not found in {_rel(tick_reducer, project_root)}")

	# 14. No pcall-wrapped Teardown player/engine state functions.
	# Teardown requires these to be called directly; pcall breaks engine dispatch.
	pcall_pattern = (
		r"pcall\("
		r"(DisablePlayerInput|EnablePlayerInput|SetPlayerWalkingSpeed|"
		r"SetPlayerCrouchSpeedScale|SetPlayerVelocity|SetPlayerParam|"
		r"ReleasePlayerGrab|SetPlayerColor|RespawnPlayerAtTransform|"
		r"DisablePlayerDamage|SetToolAmmo|GetPlayerHealth|SetPlayerHealth|"
		r"SetPlayerTransform|SetPlayerHidden|SetPlayerTool)"
	)
	pcall_hits = _search(all_hs, pcall_pattern)
	if pcall_hits:
		fail("No pcall-wrapped Teardown player state functions", pcall_hits)
	else:
		ok("No pcall-wrapped Teardown player state functions")

	# ── Summary ────────────────────────────────────────────────────────

	if failures:
		print()
		for line in failures:
			print(line, file=sys.stderr)
		fail_count = len([f for f in failures if f.startswith("[FAIL]")])
		print(f"\n[check_architecture] FAIL — {fail_count} rule(s) violated.")
		return 1

	print("\n[check_architecture] PASS — all architecture rules satisfied.")
	return 0


if __name__ == "__main__":
	raise SystemExit(main())
