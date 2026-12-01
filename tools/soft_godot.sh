#!/usr/bin/env bash
# Godot with a window but no GPU: Vulkan on the CPU (lavapipe) under Xvfb. For the screenshot
# tools, so they run on a machine with no display and never compete for the GPU.
#   tools/soft_godot.sh -s res://tools/shot.gd -- out=shots/a.png
set -euo pipefail
cd "$(dirname "$0")/.."
export VK_DRIVER_FILES=/usr/share/vulkan/icd.d/lvp_icd.x86_64.json
exec xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver vulkan --resolution 1280x720 "$@"
