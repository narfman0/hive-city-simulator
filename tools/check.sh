#!/usr/bin/env bash
# Everything that can be checked without a display: the sim tests and the headless smoke of
# the game scene. Passes only if both say so and neither log has a script error.
#   tools/check.sh
set -uo pipefail
cd "$(dirname "$0")/.."
LOGS="${CHECK_LOGS:-$(mktemp -d)}"
mkdir -p "$LOGS"
godot --headless --import > "$LOGS/import.log" 2>&1
godot --headless -s res://tools/run_tests.gd > "$LOGS/tests.log" 2>&1; t=$?
godot --headless -s res://tools/smoke.gd > "$LOGS/smoke.log" 2>&1; s=$?
grep -h "passed,\|ALL PASS\|FAILED\|FAIL \|SMOKE" "$LOGS/tests.log" "$LOGS/smoke.log"
errors=$(grep -c "SCRIPT ERROR\|Parse Error" "$LOGS/tests.log" "$LOGS/smoke.log" | awk -F: '{n+=$2} END {print n}')
echo "script errors: $errors (logs in $LOGS)"
if [[ $t -eq 0 && $s -eq 0 && $errors -eq 0 ]] && grep -q "ALL PASS" "$LOGS/tests.log" && grep -q "SMOKE OK" "$LOGS/smoke.log"; then
	echo "CHECK PASS"
else
	echo "CHECK FAIL"; exit 1
fi
