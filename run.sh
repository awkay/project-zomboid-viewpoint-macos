#!/bin/bash
# Starts Project Zomboid with the ZombieBuddy Java agent that Viewpoint needs.
#
# Start the game with this script, not with Steam's Play button. The Java
# agent option is passed only by this script.
#
# Environment variables are passed through to the game, for example:
#   MTL_HUD_ENABLED=1 ./run.sh      shows Apple's Metal performance overlay
#
# Any arguments are passed on to the game.
#
# Environment override:
#   PZ_APP  path to "Project Zomboid.app"
#           (default: the Steam install under ~/Library/Application Support)

set -euo pipefail

PZ_APP="${PZ_APP:-$HOME/Library/Application Support/Steam/steamapps/common/ProjectZomboid/Project Zomboid.app}"
JAVA_DIR="$PZ_APP/Contents/Java"

if [ ! -d "$JAVA_DIR" ]; then
    echo "Project Zomboid was not found at: $PZ_APP" >&2
    echo "Set PZ_APP to the path of 'Project Zomboid.app' and run again." >&2
    exit 1
fi
if [ ! -f "$JAVA_DIR/ZombieBuddy.jar" ]; then
    echo "ZombieBuddy.jar is not in $JAVA_DIR. Run ./install.sh first." >&2
    exit 1
fi

cd "$JAVA_DIR"
exec ../MacOS/JavaAppLauncher -javaagent:ZombieBuddy.jar -- "$@"
