#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
/Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python-exit-code 1 -P Art/atelier.py
/Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python-exit-code 1 -P Art/grounds.py
