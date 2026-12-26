#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
blender=/Applications/Blender.app/Contents/MacOS/Blender
for script in atelier gear grounds crowd; do
  "$blender" -b --factory-startup --python-exit-code 1 -P "Art/$script.py"
done
