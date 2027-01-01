#!/bin/bash
# @raycast.schemaVersion 1
# @raycast.title Start Treadmill
# @raycast.mode silent
# @raycast.packageName Treadmill
# @raycast.icon 🚶
# @raycast.argument1 { "type": "text", "placeholder": "km/h", "optional": true }
exec "$(dirname "$0")/treadmill" start "$1"
