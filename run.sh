#!/bin/bash
# Builds Boulder, installs it into Applications and opens it. On trouble it
# shows only the errors and copies them, ready to paste.
cd "$(dirname "$0")" || exit 1
LOG="${TMPDIR:-/tmp}/boulder-build.log"

stop() {
    echo
    echo "✗ $1"
    exit 1
}

xcode-select -p >/dev/null 2>&1 || {
    xcode-select --install >/dev/null 2>&1
    stop "Apple's build tools are missing. Press Install in the window that opened, wait, then run this again."
}
FREE=$(df -Pk . | awk 'NR==2 {print int($4 / 1048576)}')
if [ "${FREE:-0}" -lt 3 ]; then
    stop "Only ${FREE:-0} GB free. Empty the Trash or delete something large, then run this again."
fi

echo "Building Boulder. This takes a few minutes."
# Its own progress lines on screen, everything in the log.
./build.sh --dev --install 2>&1 | tee "$LOG" | grep --line-buffered -E '^ *(▸|✓|✗)'
if [ "${PIPESTATUS[0]}" -ne 0 ]; then
    ERRORS=$(grep -E 'error:|✗|No space left' "$LOG" | sed "s|$PWD/||" | sort -u | head -25)
    [ -n "$ERRORS" ] || ERRORS=$(tail -25 "$LOG")
    echo
    echo "$ERRORS"
    echo "$ERRORS" | pbcopy 2>/dev/null
    stop "The build stopped. The errors above are copied: paste them to Claude."
fi

open -a /Applications/Boulder.app || stop "Built, but it did not open. Open Boulder from Applications."
echo
echo "✓ Boulder is open. Click the notch: Boulder AI is the little face beside it. Or press Control + Option + S."
