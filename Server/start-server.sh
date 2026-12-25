#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Runs the Boulder message server and, if Tailscale is installed, gives it an
# https:// address that friends can reach. Stop with Control-C.
set -u
cd "$(dirname "$0")" || exit 1

TAILSCALE="$(command -v tailscale || true)"
APP="/Applications/Tailscale.app/Contents/MacOS/Tailscale"
[ -z "$TAILSCALE" ] && [ -x "$APP" ] && TAILSCALE="$APP"

# Keeps this Mac awake while people may be writing.
AWAKE=""
command -v caffeinate >/dev/null && AWAKE="caffeinate -i"

$AWAKE python3 flower_server.py serve &
SERVER=$!
trap 'kill $SERVER 2>/dev/null' EXIT
trap 'exit 0' INT TERM
sleep 1
if ! kill -0 $SERVER 2>/dev/null; then
    echo "The server could not start. Is it already running in another window?"
    exit 1
fi

echo
echo "On this Mac, use the address: http://127.0.0.1:8787"
if [ -n "$TAILSCALE" ]; then
    echo "For friends, use the https:// address that appears below."
    echo
    "$TAILSCALE" funnel 8787 || echo "Tailscale could not share the server. It still works on this Mac."
else
    echo "Friends cannot reach it yet: install Tailscale, sign in, and run this again."
fi
wait $SERVER
