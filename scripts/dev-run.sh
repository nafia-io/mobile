#!/usr/bin/env bash
# Run the Nafia app on the booted iOS simulator, in your own terminal so it outlives any Claude chat.
# Usage: mobile/scripts/dev-run.sh [ENV]   (ENV defaults to local; prod|dev|local)
# Keys while running: r = hot reload, R = hot restart, q = quit.
set -euo pipefail
cd "$(dirname "$0")/.."

ENV_NAME="${1:-local}"
udid="$(xcrun simctl list devices booted | grep -Eo '[0-9A-F]{8}-([0-9A-F]{4}-){3}[0-9A-F]{12}' | head -1 || true)"
if [ -z "$udid" ]; then
  echo "No booted simulator. Boot one first:  open -a Simulator" >&2
  exit 1
fi

exec flutter run -d "$udid" --dart-define=ENV="$ENV_NAME"
