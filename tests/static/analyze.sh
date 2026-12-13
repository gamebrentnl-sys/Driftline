#!/usr/bin/env bash
# Static analysis with luau-lsp against the Roblox API definitions.
#
#   bash tests/static/analyze.sh [definitions-file]
#
# Fails (exit 1) only on hard errors that would break the game at runtime:
#   - SyntaxError          the script does not parse
#   - Unknown require      a require path points at an instance that doesn't exist
#   - Unknown global       a typo'd or missing variable (nil at runtime)
# Everything else (type warnings, lints, deprecated APIs) is printed as a report
# but does not fail the build, because luau-lsp's strict typing reports many
# harmless cases in this codebase.
set -uo pipefail

DEFS="${1:-globalTypes.d.luau}"
if [ ! -f "$DEFS" ]; then
	echo "Roblox definitions not found at $DEFS."
	echo "Download: curl -sSfL -o globalTypes.d.luau https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/1.62.0/scripts/globalTypes.d.luau"
	exit 2
fi

rojo sourcemap default.project.json --output sourcemap.json >/dev/null
OUT="$(mktemp)"
luau-lsp analyze --definitions="$DEFS" --sourcemap=sourcemap.json --no-strict-dm-types src >"$OUT" 2>&1

# One line per diagnostic, without the "caused by" continuation lines.
DIAG="$(grep -E '\([0-9]+,[0-9]+\): [A-Za-z]+:' "$OUT" | sed -E 's# \[[^]]*\]##; s#^.*/(src/)#\1#' | sort -u)"
HARD="$(printf '%s\n' "$DIAG" | grep -E 'SyntaxError|Unknown require|Unknown global' || true)"
DEPRECATED="$(printf '%s\n' "$DIAG" | grep -E 'DeprecatedApi|DeprecatedGlobal' || true)"

total=$(printf '%s\n' "$DIAG" | grep -c . || true)
hard=$(printf '%s\n' "$HARD" | grep -c . || true)
echo "luau-lsp: $total diagnostics, $hard hard errors"
if [ -n "$DEPRECATED" ]; then
	echo
	echo "Deprecated API use (report only):"
	printf '%s\n' "$DEPRECATED"
fi
echo
echo "Other diagnostics (report only):"
printf '%s\n' "$DIAG" | grep -vE 'SyntaxError|Unknown require|Unknown global|DeprecatedApi|DeprecatedGlobal' || true
rm -f "$OUT"

if [ "$hard" -gt 0 ]; then
	echo
	echo "Hard errors:"
	printf '%s\n' "$HARD"
	exit 1
fi
