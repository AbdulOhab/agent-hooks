# reminder-sound — Claude Code hook: chime until you answer

When Claude stops to ask for permission, a soft sound plays and **repeats every 45 s** until you
respond (or about 9 minutes pass). Answering the prompt, sending a message, or any tool finishing
silences it. One loop per session, so answering one Claude window does not silence another.

Linux only: it uses `paplay` (PulseAudio / PipeWire-Pulse) and the freedesktop sound theme.

## Files

| File | What it is |
|---|---|
| `reminder-sound.sh` | The hook. `start` begins this session's reminder loop, `stop` ends it. Needs `bash`, `jq`, `paplay`, `setsid`, `pkill`. |
| `message.oga` | The chime (from the freedesktop sound theme, see [Credits](#credits)). The script plays the copy next to itself and falls back to `/usr/share/sounds/freedesktop/stereo/message.oga` if it is missing. |

## How to use it

1. Copy both files and make the script executable:
   ```bash
   cp reminder-sound.sh message.oga ~/.claude/hooks/ && chmod +x ~/.claude/hooks/reminder-sound.sh
   ```
2. Register it in `~/.claude/settings.json` (merge into the existing `hooks`, never replace the file):
   ```json
   "hooks": {
     "PermissionRequest": [
       { "matcher": "", "hooks": [
         { "type": "command", "command": "~/.claude/hooks/reminder-sound.sh start", "timeout": 10, "async": true }
       ] }
     ],
     "UserPromptSubmit": [
       { "hooks": [
         { "type": "command", "command": "~/.claude/hooks/reminder-sound.sh stop", "timeout": 10, "async": false }
       ] }
     ],
     "PostToolUse": [
       { "matcher": "", "hooks": [
         { "type": "command", "command": "~/.claude/hooks/reminder-sound.sh stop", "timeout": 10, "async": true }
       ] }
     ],
     "SessionEnd": [
       { "hooks": [
         { "type": "command", "command": "~/.claude/hooks/reminder-sound.sh stop", "timeout": 10, "async": false }
       ] }
     ]
   }
   ```
   Want a reminder also when Claude **finishes a turn** or sends a **notification**? Add the same
   `start` entry under `Stop` and/or `Notification`. The script handles them; they are just not
   wired by default because a chime after every finished turn gets noisy.
3. **Prove it fires.** Trigger a permission prompt, then:
   ```bash
   tail "${XDG_RUNTIME_DIR:-/tmp}/claude-reminder/debug.log"
   ```
   You should see `start event=PermissionRequest`, `loop … started`, `loop … played`, and a
   `stop event=…` line once you answer. Hook changes made mid-session load only after `/hooks`
   or a restart.

## Tuning

Edit the variables at the top of the script:

| Variable | Default | Meaning |
|---|---|---|
| `SOUND` | `message.oga` next to the script | Any file `paplay` can play (`.oga`, `.ogg`, `.wav`, …) |
| `VOLUME` | `40000` | `paplay` scale, 65536 = 100% |
| `INTERVAL` | `45` | Seconds between plays |
| `MAX` | `12` | Plays before giving up (12 × 45 s ≈ 9 min) |

## How it works

- State lives in `$XDG_RUNTIME_DIR/claude-reminder/` (falls back to `/tmp`): one `<session_id>.pid`
  per Claude session, plus `debug.log`.
- `start` exits early if this session's loop is already running. A permission prompt can fire two
  hooks, and this keeps the sound from doubling.
- The loop runs under `setsid` in its own process group. `stop` sends SIGKILL to the whole group,
  so no `sleep` or `paplay` child outlives it. If the pid file has gone missing, it also
  `pkill`s by the pid-file path, which appears in the loop's command line.
- The script always exits 0, so it never blocks or alters Claude's behaviour.

## Limitations

- Linux + PulseAudio/PipeWire only. On macOS, swap `paplay --volume=…` for `afplay`.
- `debug.log` grows without limit, but `$XDG_RUNTIME_DIR` is a tmpfs cleared on logout or reboot.
- Without `jq`, every session shares the id `default`, so answering in one window silences all of them.
- `stop` runs `pkill -9 -f "claude-reminder/<session_id>.pid"`, which kills **any** process whose
  command line contains that string, not only the loop. Normal use never hits this, but a shell
  command that literally contains the path (e.g. a test written as `bash -c '…'`) will be
  killed. Put such tests in a file and run the file.

## Credits

`message.oga` is copied unchanged from the [freedesktop sound theme](https://freedesktop.org/wiki/Specifications/sound-theme-spec)
(`sound-theme-freedesktop` 0.8). Copyright Ivica Bukvic, from the "Borealis" sound theme, licensed
[CC-BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0/). The license applies to that file only.
