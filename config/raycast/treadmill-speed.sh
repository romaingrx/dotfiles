#!/bin/bash
# @raycast.schemaVersion 1
# @raycast.title Set Treadmill Speed
# @raycast.mode silent
# @raycast.packageName Treadmill
# @raycast.icon 🎚️
# @raycast.argument1 { "type": "text", "placeholder": "km/h" }
exec "$(dirname "$0")/treadmill" speed "$1"
