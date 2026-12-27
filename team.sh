#!/bin/bash
# The Boulder team: three Claude Code sessions with two jobs each, one per panel.
#   ./team.sh 1         the lead; the first time it also gets everything ready
#   ./team.sh 2 and 3   the others
# The rest is what the teammates use among themselves; see team/RULES.md.
HERE="$(cd "$(dirname "$0")" && pwd -P)"
cd "$HERE" || exit 1
COMMON="$(cd "$(git rev-parse --git-common-dir)" && pwd -P)" || exit 1
MAIN="$(dirname "$COMMON")"
TEAM="${BOULDER_TEAM:-$HOME/Boulder-team}"
BASE=flower-polish
BOARD="$TEAM/board.md"
STATE="$TEAM/state-3"
LIB="$TEAM/library"

# Fixed versions, so what the teammates read cannot change overnight.
SKILLS_SHA=688f28b
PLUGINS_SHA=3f7f415
BLOG_SHA=717b06d

stop() { echo "✗ $1" >&2; exit 1; }

name_of() {
    case "$1" in
        1) echo lead ;; 2) echo control ;; 3) echo brain ;;
        *) stop "There are teammates 1 to 3." ;;
    esac
}

place_of() { if [ "$1" = 1 ]; then echo "$MAIN"; else echo "$TEAM/$1-$(name_of "$1")"; fi; }

# Which teammate is calling, from the folder it works in.
me() {
    case "$HERE" in
        "$MAIN") echo 1 ;;
        "$(cd "$TEAM" 2>/dev/null && pwd -P)"/[23]-*) basename "$HERE" | cut -c1 ;;
        *) stop "Run this in a teammate's folder." ;;
    esac
}

say() { echo "- $(date '+%H:%M') **$(name_of "$1")**: $2" >> "$BOARD"; }

clean() { [ -z "$(git status --porcelain --untracked-files=no)" ] || stop "Commit your changes first."; }

fetch_at() { # address, folder, commit, paths…
    local url="$1" dir="$LIB/$2" sha="$3"; shift 3
    if [ ! -d "$dir/.git" ]; then
        rm -rf "$dir"
        git clone -q --filter=blob:none --no-checkout "$url" "$dir" || return 1
    fi
    [ $# -eq 0 ] || git -C "$dir" sparse-checkout set "$@" || return 1
    git -C "$dir" checkout -q --detach "$sha"
}

setup() {
    command -v claude >/dev/null || stop "Claude Code is missing. Install it, then run this again."
    [ "$HERE" = "$MAIN" ] || stop "Run setup in $MAIN."
    [ "$(git branch --show-current)" = "$BASE" ] || stop "This folder is not on $BASE. Run: git checkout $BASE"
    clean
    local free; free=$(df -Pk "$HOME" | awk 'NR==2 {print int($4 / 1048576)}')
    [ "${free:-0}" -ge 6 ] || stop "Only ${free:-0} GB free, and the team needs 6. Empty the Trash or delete something large, then run this again."
    mkdir -p "$STATE" "$LIB"
    [ -f "$BOARD" ] || echo "# Boulder team board" > "$BOARD"

    echo "▸ Getting the skills"
    fetch_at https://github.com/mattpocock/skills.git skills "$SKILLS_SHA" || stop "Could not get mattpocock/skills. Check the internet connection."
    fetch_at https://github.com/cursor/plugins.git plugins "$PLUGINS_SHA" harness/pstack/claude-code thermos || stop "Could not get cursor/plugins."
    fetch_at https://github.com/karpathy/karpathy.github.io.git blog "$BLOG_SHA" _posts || stop "Could not get Karpathy's blog."

    if [ -z "$BOULDER_NO_GSTACK" ]; then
        echo "▸ Installing gstack (a minute or two)"
        local gstack="$HOME/.claude/skills/gstack"
        if [ ! -d "$gstack" ]; then
            mkdir -p "$HOME/.claude/skills"
            git clone -q --branch stable --single-branch --depth 1 https://github.com/garrytan/gstack.git "$gstack" || stop "Could not get gstack."
        fi
        # The team can work without it, so trouble here does not end the setup.
        if (cd "$gstack" && GSTACK_UPDATE_CHANNEL=stable ./setup --yes) > "$TEAM/gstack.log" 2>&1 < /dev/null; then
            "$gstack/bin/gstack-config" set telemetry off >/dev/null 2>&1
        else
            echo "  gstack did not install; the team works without it. Why: $TEAM/gstack.log"
        fi
    fi

    echo "▸ Making a folder for each teammate"
    git worktree prune
    local n dir branch
    for n in 2 3; do
        dir="$(place_of $n)"; branch="team/$(name_of $n)"
        [ -e "$dir/.git" ] && continue
        if git show-ref -q --verify "refs/heads/$branch"; then
            git worktree add -q "$dir" "$branch" || stop "Could not make $dir."
        else
            git worktree add -q -b "$branch" "$dir" "$BASE" || stop "Could not make $dir."
        fi
    done
    # Work of the earlier team of six is not lost: the lead looks at it.
    local old
    for old in 2-look 3-voice 4-ai 5-hands 6-check; do
        [ -e "$TEAM/$old/.git" ] || continue
        if [ -n "$(git -C "$TEAM/$old" status --porcelain)" ] || ! git merge-base --is-ancestor "team/${old#*-}" "$BASE"; then
            say 1 "OLD WORK in $TEAM/$old, not landed yet"
        fi
    done
    touch "$STATE/set-up"
    echo "✓ The team is ready."
}

start() {
    local n="$1" dir; dir="$(place_of "$n")"
    if [ "$n" = 1 ] && [ ! -f "$STATE/set-up" ]; then setup; fi
    [ -f "$STATE/set-up" ] && [ -e "$dir/.git" ] || stop "Start panel 1 first and wait until Claude opens there. Then paste this again."
    cd "$dir" || exit 1
    local plugins=(--plugin-dir "$LIB/skills")
    if [ "$n" = 3 ]; then plugins+=(--plugin-dir "$LIB/plugins/thermos")
    else plugins+=(--plugin-dir "$LIB/plugins/harness/pstack/claude-code"); fi
    # Edits and the team's own commands go through. Anything else, a push above all, asks.
    exec claude "Read the board with ./team.sh board, then start on both of your jobs." \
        --name "Boulder $n $(name_of "$n")" "${plugins[@]}" \
        --permission-mode acceptEdits \
        --append-system-prompt "$(cat "$MAIN/team/RULES.md" "$MAIN/team/$n-$(name_of "$n").md")" \
        --add-dir "$TEAM" \
        --allowedTools "Bash(./team.sh *)" "Bash(./run.sh)" "Bash(git add *)" "Bash(git commit *)" "Bash(git status *)" "Bash(git diff *)" "Bash(git log *)" "Bash(git show *)"
}

# One at a time: three compilers at once would be too much for the Mac.
check() {
    local n lock="$STATE/checking" waited=0 pid; n=$(me) || exit 1
    until mkdir "$lock" 2>/dev/null; do
        pid=$(cat "$lock/pid" 2>/dev/null)
        if [ -n "$pid" ] && ! kill -0 "$pid" 2>/dev/null; then rm -rf "$lock"; continue; fi
        [ $waited -lt 540 ] || stop "Someone else is still checking. Try again in a few minutes."
        sleep 5; waited=$((waited + 5))
    done
    echo $$ > "$lock/pid"
    trap 'rm -rf "$STATE/checking"' EXIT
    trap 'exit 1' INT TERM
    local log="$STATE/check-$n.log"
    ./build.sh --dev --check > "$log" 2>&1
    local code=$?
    grep -E 'error:|✗' "$log" | sed "s|$HERE/||" | sort -u | head -40
    if [ $code -eq 0 ]; then echo "✓ No errors."; else echo "✗ Errors. Everything: $log"; fi
    return $code
}

ready() {
    local n; n=$(me) || exit 1
    [ "$n" != 1 ] || stop "The lead has nobody to hand over to."
    [ -n "$1" ] || stop 'Say what changed: ./team.sh ready "…"'
    clean
    git merge-base --is-ancestor "$BASE" HEAD || stop "Run ./team.sh sync first."
    [ "$(git rev-parse HEAD)" != "$(git rev-parse "$BASE")" ] || stop "There is nothing new to hand over."
    git rev-parse HEAD > "$STATE/ready-$n"
    say "$n" "READY $(git rev-parse --short HEAD): $1"
    echo "✓ Handed over."
}

sync() {
    [ "$(me)" != 1 ] || stop "The lead already works on $BASE."
    clean
    git merge -q --no-edit "$BASE" && echo "✓ Up to date with $BASE."
}

# The review counts for exactly the commit that was read. The lead reads 3's own work.
pass() {
    local n sha; n=$(me) || exit 1
    name_of "$1" >/dev/null || exit 1
    if [ "$1" = 3 ]; then [ "$n" = 1 ] || stop "The lead reviews teammate 3's work."
    else [ "$n" = 3 ] || stop "Teammate 3 reviews this."; fi
    sha=$(git rev-parse --verify -q "$2^{commit}") || stop "Say which commit you read: ./team.sh pass $1 <commit>"
    [ "$sha" = "$(cat "$STATE/ready-$1" 2>/dev/null)" ] || stop "That is not what $(name_of "$1") handed over last."
    echo "$sha" > "$STATE/passed-$1"
    say "$n" "PASSED $(name_of "$1") $(git rev-parse --short "$sha")"
    echo "✓ Passed."
}

land() {
    [ "$(me)" = 1 ] || stop "Only the lead lands work."
    local name sha; name=$(name_of "$1") || exit 1
    sha=$(cat "$STATE/passed-$1" 2>/dev/null) || stop "$name's work has not been passed yet."
    [ "$sha" = "$(cat "$STATE/ready-$1" 2>/dev/null)" ] || stop "$name changed it after the review. Wait for a new pass."
    clean
    if git merge-base --is-ancestor "$sha" HEAD; then echo "Already landed."; return; fi
    git merge -q --no-ff -m "Land $name's work" "$sha" || stop "Conflict. Fix it, or run git merge --abort and ask $name to sync."
    say 1 "LANDED $name $(git rev-parse --short "$sha")"
    echo "✓ Landed."
}

status() {
    local n r p
    for n in 2 3; do
        r=$(cat "$STATE/ready-$n" 2>/dev/null); p=$(cat "$STATE/passed-$n" 2>/dev/null)
        if [ -z "$r" ]; then echo "$n $(name_of $n): working"
        elif git merge-base --is-ancestor "$r" "$BASE"; then echo "$n $(name_of $n): ${r:0:8} landed"
        elif [ "$r" = "$p" ]; then echo "$n $(name_of $n): ${r:0:8} passed, to be landed"
        else echo "$n $(name_of $n): ${r:0:8} waits for the review"; fi
    done
}

# Until someone else writes on the board, at most nine minutes.
wait_for() {
    local before i n mine new; n=$(me) || exit 1; mine="**$(name_of "$n")**:"
    before=$(wc -l < "$BOARD")
    for i in $(seq 1 "${BOULDER_WAIT:-108}"); do
        new=$(tail -n +"$((before + 1))" "$BOARD" | grep -vF "$mine")
        [ -z "$new" ] || { echo "$new"; return; }
        sleep 5
    done
    echo "Nothing new."
}

case "$1" in
    setup) setup ;;
    [1-3]) start "$1" ;;
    board) tail -n 40 "$BOARD"; echo; status ;;
    say) [ -n "$2" ] || stop "Say what?"; n=$(me) || exit 1; say "$n" "$2" ;;
    check) check ;;
    ready) ready "$2" ;;
    sync) sync ;;
    pass) pass "$2" "$3" ;;
    land) land "$2" ;;
    wait) wait_for ;;
    *) echo "./team.sh 1 in the first panel. When Claude is open there, ./team.sh 2 and ./team.sh 3 in two more." ;;
esac
