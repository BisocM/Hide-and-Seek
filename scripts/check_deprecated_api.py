#!/usr/bin/env python3
"""Deprecated Teardown API checker — fails the build if any deprecated function is used.

Scans all .lua files under hs/ (and the project root) for calls to deprecated
Teardown engine functions. Each entry maps a deprecated name to its replacement
or removal reason.

To add a new deprecated function, add it to DEPRECATED_FUNCTIONS below.

Exits non-zero if any deprecated call is found.
"""
from __future__ import annotations

import os
import re
import sys

# ──────────────────────────────────────────────────────────────────────
# Deprecated function registry.
# Key   = deprecated function name (exact match as a word boundary).
# Value = human-readable replacement guidance.
# ──────────────────────────────────────────────────────────────────────
DEPRECATED_FUNCTIONS: dict[str, str] = {
    # ── Confirmed removed (v2.0.0 changelog) ──────────────────────────
    "GetPlayerRigTransform":
        "Removed in v2.0.0. Use GetPlayerRigWorldTransform instead.",

    # ── Removed from v2.0.0 API surface ───────────────────────────────
    "EnablePlayerDamage":
        "Removed in v2.0.0. Use DisablePlayerDamage(playerId, false) to re-enable.",
    "EnablePlayerInput":
        "Removed in v2.0.0. Use DisablePlayerInput(playerId, false) to re-enable.",

    # ── Legacy single-player-era functions ─────────────────────────────
    "SetPlayerTransformEx":
        "Legacy. Use SetPlayerTransformWithPitch instead.",
    "GetPlayerTransformEx":
        "Legacy. Use GetPlayerTransformWithPitch instead.",

    # ── Deprecated input functions ─────────────────────────────────────
    "InputLastKey":
        "Legacy. Use InputLastPressedKey instead.",

    # ── Deprecated camera functions ────────────────────────────────────
    "SetCameraOffset":
        "Legacy. Use SetCameraOffsetTransform instead.",

    # ── Deprecated tool functions ──────────────────────────────────────
    "SetToolActive":
        "Legacy. Use SetToolEnabled instead.",
    "GetToolActive":
        "Legacy. Use IsToolEnabled instead.",

    # ── Deprecated spawn functions ─────────────────────────────────────
    "SpawnPrefab":
        "Legacy. Use Spawn instead.",

    # ── Deprecated entity functions ────────────────────────────────────
    "GetTagString":
        "Legacy. Use GetTagValue instead.",
    "SetTagString":
        "Legacy. Use SetTag with value parameter instead.",

    # ── Deprecated query functions ─────────────────────────────────────
    "QuerySphere":
        "Legacy. Use QueryClosestPoint or QueryAabbShapes instead.",

    # ── Deprecated body functions ──────────────────────────────────────
    "MakeBodyDynamic":
        "Legacy. Use SetBodyDynamic(body, true) instead.",

    # ── Deprecated vehicle functions ───────────────────────────────────
    "DriveVehicleTo":
        "Legacy. Use DriveVehicle instead.",

    # ── Deprecated UI functions ────────────────────────────────────────
    "UiTextButton_":
        "Legacy internal. Use UiTextButton instead.",
    "UiImageButton_":
        "Legacy internal. Use UiImageButton instead.",

    # ── Deprecated sound functions ─────────────────────────────────────
    "SoundPlay":
        "Legacy. Use PlaySound instead.",
    "SoundLoop":
        "Legacy. Use PlayLoop instead.",

    # ── Deprecated misc functions ──────────────────────────────────────
    "RespawnPlayerAtLocation":
        "Legacy. Use RespawnPlayerAtTransform instead.",
    "GetPlayerGround":
        "Legacy. Use IsPlayerGrounded instead.",
}


def _find_lua(root: str) -> list[str]:
    result = []
    for dirpath, _, filenames in os.walk(root):
        # Skip build artifacts.
        basename = os.path.basename(dirpath)
        if basename.startswith("."):
            continue
        for f in filenames:
            if f.endswith(".lua"):
                result.append(os.path.join(dirpath, f))
    return sorted(result)


def _rel(path: str, root: str) -> str:
    return os.path.relpath(path, root).replace("\\", "/")


def main() -> int:
    project_root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    hs_root = os.path.join(project_root, "hs")

    if not os.path.isdir(hs_root):
        print("[check_deprecated_api] error: hs/ not found", file=sys.stderr)
        return 2

    # Collect all Lua files under hs/ plus project-root scripts.
    lua_files = _find_lua(hs_root)
    # Also check root-level .lua files (main.lua, options.lua, etc.).
    for f in os.listdir(project_root):
        if f.endswith(".lua"):
            lua_files.append(os.path.join(project_root, f))

    # Build a single regex that matches any deprecated function name as a word.
    names = sorted(DEPRECATED_FUNCTIONS.keys())
    pattern = re.compile(
        r"\b(" + "|".join(re.escape(n) for n in names) + r")\b"
    )

    violations: list[tuple[str, int, str, str, str]] = []

    for fpath in lua_files:
        try:
            with open(fpath, "r", encoding="utf-8", errors="replace") as f:
                for line_num, line in enumerate(f, 1):
                    stripped = line.strip()
                    # Skip comments.
                    if stripped.startswith("--"):
                        continue
                    match = pattern.search(line)
                    if match:
                        func_name = match.group(1)
                        reason = DEPRECATED_FUNCTIONS[func_name]
                        violations.append((
                            fpath, line_num, stripped, func_name, reason
                        ))
        except OSError:
            continue

    if violations:
        print(f"[check_deprecated_api] FAIL — {len(violations)} deprecated API call(s) found:\n")
        for fpath, line_num, text, func_name, reason in violations:
            rel_path = _rel(fpath, project_root)
            print(f"  {rel_path}:{line_num}")
            print(f"    {text}")
            print(f"    -> {func_name}: {reason}")
            print()
        return 1

    print(f"[check_deprecated_api] PASS — scanned {len(lua_files)} file(s), "
          f"{len(DEPRECATED_FUNCTIONS)} deprecated function(s) checked, none found.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
