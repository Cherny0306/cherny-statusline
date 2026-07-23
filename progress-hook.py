#!/usr/bin/env python3
"""Claude Code statusline progress hook.

Called by settings.json hooks to record the live generation phase for the
current session, so the statusline can render a real streaming indicator.

Usage (from a hook command):
    python3 ~/.claude/progress-hook.py thinking    # UserPromptSubmit
    python3 ~/.claude/progress-hook.py streaming   # MessageDisplay
    python3 ~/.claude/progress-hook.py idle        # Stop / StopFailure

Reads the hook JSON from stdin (needs session_id), writes a small JSON state
file keyed by session_id. Designed to be fast and to never fail loudly — any
error is swallowed so it cannot break the session.
"""

import json
import os
import sys
import time

STATE_FILE = os.path.join(os.path.expanduser("~"), ".claude", ".progress-state.json")
TTL_SECONDS = 30 * 60  # prune entries untouched for 30 min


def load_state():
    try:
        with open(STATE_FILE, "r", encoding="utf-8") as f:
            data = json.load(f)
        return data if isinstance(data, dict) else {}
    except Exception:
        return {}


def save_state(state):
    try:
        os.makedirs(os.path.dirname(STATE_FILE), exist_ok=True)
        tmp = STATE_FILE + ".tmp"
        with open(tmp, "w", encoding="utf-8") as f:
            json.dump(state, f)
        os.replace(tmp, STATE_FILE)
    except Exception:
        pass


def main():
    phase = sys.argv[1] if len(sys.argv) > 1 else "idle"

    # Read session_id from the hook's stdin JSON payload
    session_id = ""
    try:
        raw = sys.stdin.read()
        if raw.strip():
            payload = json.loads(raw)
            session_id = str(payload.get("session_id") or "")
    except Exception:
        pass
    if not session_id:
        session_id = "_default"

    now = time.time()
    state = load_state()
    entry = state.get(session_id, {}) if isinstance(state.get(session_id), dict) else {}

    if phase == "thinking":
        entry = {"phase": "thinking", "batches": 0,
                 "submit_ts": now, "update_ts": now}
    elif phase == "streaming":
        entry["phase"] = "streaming"
        entry["batches"] = int(entry.get("batches", 0)) + 1
        entry.setdefault("submit_ts", now)
        entry["stream_ts"] = now
        entry["update_ts"] = now
    else:  # idle
        entry["phase"] = "idle"
        entry["update_ts"] = now

    state[session_id] = entry

    # Prune stale entries
    state = {k: v for k, v in state.items()
             if (now - float(v.get("update_ts", now))) < TTL_SECONDS}

    save_state(state)


if __name__ == "__main__":
    try:
        main()
    except Exception:
        pass  # never break the session over a status indicator
    sys.exit(0)
