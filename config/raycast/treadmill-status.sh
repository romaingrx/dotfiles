#!/bin/bash
# @raycast.schemaVersion 1
# @raycast.title Treadmill Status
# @raycast.mode compact
# @raycast.packageName Treadmill
# @raycast.icon 📊
exec "$(dirname "$0")/treadmill" status
