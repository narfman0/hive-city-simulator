#!/usr/bin/env bash
# Renders the standard set of pictures of the starter hive into shots/ (git-ignored), on the
# CPU. Each picture is its own Godot run and takes minutes, so they run a few at a time.
#   tools/shots.sh            # all
#   tools/shots.sh deck5 sump # only the named ones
# Look at the pictures afterwards: a run that wrote a file has not thereby drawn it right.
set -uo pipefail
cd "$(dirname "$0")/.."
mkdir -p shots
declare -A SHOTS=(
	[deck5]="ticks=600 deck=5 pitch=50 yaw=35 dist=150"
	[deck5_close]="ticks=600 deck=5 pitch=38 yaw=120 dist=55 x=30 z=-40 ui=0"
	[deck1_old]="ticks=2400 deck=1 pitch=48 yaw=35 dist=120 ui=0"
	[deck1_close]="ticks=2400 deck=1 pitch=35 yaw=200 dist=50 x=-40 z=-50 ui=0"
	[sump]="ticks=2400 deck=0 pitch=55 yaw=35 dist=140"
	[shaft]="ticks=1200 deck=5 pitch=78 yaw=10 dist=60 ui=0"
	[outside]="ticks=600 exterior=1 pitch=24 yaw=40 dist=300 ui=0"
	[ov_stench]="ticks=1200 deck=2 overlay=stench pitch=60 yaw=35 dist=170"
	[ov_water]="ticks=300 deck=5 overlay=water pitch=60 yaw=35 dist=170"
	[ov_sewage]="ticks=300 deck=2 overlay=sewage pitch=60 yaw=35 dist=170"
	[ov_structure]="ticks=1200 deck=4 overlay=structure pitch=55 yaw=35 dist=110 x=45 z=45"
	[no_art]="ticks=600 deck=5 art=0 pitch=50 yaw=35 dist=150 ui=0"
)
names=("$@")
[[ ${#names[@]} -eq 0 ]] && names=("${!SHOTS[@]}")
JOBS="${JOBS:-4}"
running=0
for name in "${names[@]}"; do
	args="${SHOTS[$name]:-}"
	if [[ -z "$args" ]]; then echo "no such shot: $name"; continue; fi
	( timeout 900 tools/soft_godot.sh -- shot="shots/$name.png" $args > "shots/$name.log" 2>&1
	  if grep -q "^wrote" "shots/$name.log" && ! grep -q "SCRIPT ERROR" "shots/$name.log"; then echo "ok   $name"; else echo "FAIL $name (see shots/$name.log)"; fi ) &
	running=$((running + 1))
	sleep 3  # xvfb-run -a races for a display number when started together
	if (( running >= JOBS )); then wait -n; running=$((running - 1)); fi
done
wait
