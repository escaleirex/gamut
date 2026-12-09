#!/usr/bin/env bash
# Installs dist/Gamut.app into /Applications and relaunches it, waiting for the old copy to quit
# (opening it while it is still shutting down would just reactivate the dying process).
set -euo pipefail
cd "$(dirname "$0")/.."

pkill -x Gamut || true
for _ in $(seq 1 50); do
    pgrep -x Gamut >/dev/null || break
    sleep 0.1
done
pkill -9 -x Gamut 2>/dev/null || true
rm -rf /Applications/Gamut.app
cp -R dist/Gamut.app /Applications/Gamut.app
open /Applications/Gamut.app
sleep 3
pgrep -x Gamut >/dev/null && echo "Gamut is running" || { echo "Gamut did not start" >&2; exit 1; }
