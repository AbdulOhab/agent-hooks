#!/usr/bin/env bash
# Temporary: a soft reminder sound that repeats until the user answers.
#   start: start this session's reminder loop unless one is running (Stop, Notification, PermissionRequest hooks)
#   stop:  end it (UserPromptSubmit, PostToolUse, SessionEnd hooks)
# One loop per Claude session, so answering one session does not silence another.
# While the hooks are being checked, every run and every play is logged to $XDG_RUNTIME_DIR/claude-reminder/debug.log.

# The message.oga shipped next to this script; the system's freedesktop copy if it is missing.
SOUND="$(dirname "$(readlink -f "$0")")/message.oga"
[ -f "$SOUND" ] || SOUND=/usr/share/sounds/freedesktop/stereo/message.oga
VOLUME=40000   # paplay's scale: 65536 is 100%
INTERVAL=45    # seconds between reminders
MAX=12         # plays before giving up (about 9 minutes)

input=$(cat)
session=$(printf '%s' "$input" | jq -r '.session_id // "default"' 2>/dev/null)
session=${session:-default}
dir="${XDG_RUNTIME_DIR:-/tmp}/claude-reminder"
mkdir -p "$dir"
pidfile="$dir/$session.pid"
log="$dir/debug.log"
echo "$(date '+%F %T') $1 event=$(printf '%s' "$input" | jq -r '.hook_event_name // "?"' 2>/dev/null) session=$session" >> "$log"

# Ends this session's loop with its sleep and paplay. SIGKILL, so nothing in the loop can outlive it.
stop_loop() {
    if [ -f "$pidfile" ]; then
        kill -9 -- "-$(cat "$pidfile")" 2>/dev/null
        rm -f "$pidfile"
    fi
    # A loop of this session left without its pid file: its command line names the file.
    pkill -9 -f -- "claude-reminder/$session.pid" 2>/dev/null
}

case "$1" in
    stop)
        stop_loop
        ;;
    start)
        # A loop already calling (a permission prompt fires two hooks) keeps going, so the sound does not double.
        if [ -f "$pidfile" ] && kill -0 "$(cat "$pidfile")" 2>/dev/null; then
            exit 0
        fi
        setsid bash -c '
            echo "$(date +%T) loop $$ started" >>"$6"
            for _ in $(seq "$1"); do
                if paplay --volume="$2" "$3" 2>>"$6"; then echo "$(date +%T) loop $$ played" >>"$6"; else echo "$(date +%T) loop $$ paplay failed" >>"$6"; fi
                sleep "$4"
            done
            echo "$(date +%T) loop $$ finished" >>"$6"
            rm -f "$5"
        ' _ "$MAX" "$VOLUME" "$SOUND" "$INTERVAL" "$pidfile" "$log" </dev/null >/dev/null 2>&1 &
        echo $! > "$pidfile"
        ;;
esac

exit 0
