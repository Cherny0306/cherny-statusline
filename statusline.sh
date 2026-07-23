#!/usr/bin/env python3
"""Claude Code Status Line — multi-line with icons and token bars.
Line 1: Model · Agent/Dir · Git branch
Line 2: Rate limits · Cost · Duration · Time
Line 3: Token in [bar] · Token out · Cache
Line 4: Context [bar] %
"""

import json
import os
import sys
import subprocess
import time
import io
from datetime import datetime

if sys.platform == 'win32':
    sys.stdin = io.TextIOWrapper(sys.stdin.buffer, encoding='utf-8', errors='replace')
    sys.stdout = io.TextIOWrapper(sys.stdout.buffer, encoding='utf-8', errors='replace')


def get(obj, *keys, default=None):
    for k in keys:
        if not isinstance(obj, dict) or k not in obj:
            return default
        obj = obj[k]
    return obj if obj is not None else default


def fmt_tok(n):
    if n is None or n <= 0:
        return "0"
    if n >= 1_000_000:
        m = n / 1_000_000
        return f"{m:.0f}m" if m == int(m) else f"{m:.1f}m"
    if n >= 1000:
        k = n / 1000
        return f"{k:.0f}k" if k == int(k) else f"{k:.1f}k"
    return str(int(n))


def fmt_ctx_sz(n):
    if n is None or n <= 0:
        return ""
    if n >= 1_000_000:
        m = n / 1_000_000
        return f"{m:.0f}m" if m == int(m) else f"{m:.1f}m"
    k = n / 1000
    return f"{k:.0f}k" if k == int(k) else f"{k:.1f}k"


def fmt_dur(ms):
    if ms is None or ms <= 0:
        return ""
    s = ms / 1000
    if s >= 3600:
        h = s / 3600
        return f"{h:.1f}h"
    if s >= 60:
        m = s / 60
        return f"{m:.0f}m"
    return f"{s:.0f}s"


def fmt_cost(v):
    if v is None or v < 0.001:
        return ""
    return f"${v:.2f}"


def make_bar(pct, width=8, full='█', empty='░'):
    """Draw a progress bar: ████░░░░"""
    p = max(0, min(100, int(float(pct))))
    filled = max(0, min(width, round(p / 100 * width)))
    return full * filled + empty * (width - filled)


def bar_color(pct):
    if pct >= 90:
        return RED
    elif pct >= 70:
        return YELLOW
    return GREEN


# ── Live streaming indicator ──
# The hook (progress-hook.py) writes a per-session phase to
# ~/.claude/.progress-state.json. We read it here to render a real progress
# bar that animates while the assistant responds.
SPINNER = ['⠋', '⠙', '⠹', '⠸', '⠼', '⠴', '⠦', '⠧', '⠇', '⠏']
_PROGRESS_FILE = os.path.join(os.path.expanduser("~"), ".claude", ".progress-state.json")


def read_progress(session_id):
    try:
        with open(_PROGRESS_FILE, "r", encoding="utf-8") as f:
            st = json.load(f)
        if isinstance(st, dict) and session_id and session_id in st:
            e = st[session_id]
            if isinstance(e, dict):
                return e
    except Exception:
        pass
    return None


def progress_line(session_id, width=14):
    """Render the live Progress bar (▰▱) based on the current generation phase."""
    e = read_progress(session_id)
    phase = e.get("phase") if e else None
    full, empty = '▰', '▱'

    if phase == "streaming":
        batches = int(e.get("batches", 0) or 0)
        filled = max(0, min(width, batches))
        bar = full * filled + empty * (width - filled)
        return (f"{CYAN_B}📡 Streaming{RESET} {CYAN}{bar}{RESET} "
                f"{GRAY}{batches} blk{RESET}")

    if phase == "thinking":
        elapsed = time.time() - float(e.get("submit_ts", time.time()))
        spin = SPINNER[int(elapsed) % len(SPINNER)]
        bar = empty * width
        return f"{BLUE_B}💭 {spin} Thinking{RESET} {BLUE}{bar}{RESET}"

    # idle / unknown
    bar = empty * width
    return f"{GRAY}✅ Ready{RESET} {GRAY}{bar}{RESET}"


def git_info(cache_file, max_age=5):
    try:
        if os.path.exists(cache_file):
            mtime = os.path.getmtime(cache_file)
            if time.time() - mtime < max_age:
                with open(cache_file, 'r', encoding='utf-8') as f:
                    parts = f.read().strip().split('|')
                    if len(parts) == 3:
                        return parts[0], parts[1], parts[2]
    except Exception:
        pass

    branch, staged, modified = "", "", ""
    try:
        r = subprocess.run(["git", "rev-parse", "--git-dir"], capture_output=True, text=True, timeout=3)
        if r.returncode == 0:
            br = subprocess.run(["git", "branch", "--show-current"], capture_output=True, text=True, timeout=3)
            branch = br.stdout.strip()
            if not branch:
                br2 = subprocess.run(["git", "rev-parse", "--short", "HEAD"], capture_output=True, text=True, timeout=3)
                branch = br2.stdout.strip()
            st = subprocess.run(["git", "diff", "--cached", "--numstat"], capture_output=True, text=True, timeout=3)
            staged = str(len([l for l in st.stdout.strip().split('\n') if l]))
            md = subprocess.run(["git", "diff", "--numstat"], capture_output=True, text=True, timeout=3)
            modified = str(len([l for l in md.stdout.strip().split('\n') if l]))
    except Exception:
        pass

    try:
        os.makedirs(os.path.dirname(cache_file), exist_ok=True)
        with open(cache_file, 'w', encoding='utf-8') as f:
            f.write(f"{branch}|{staged}|{modified}")
    except Exception:
        pass
    return branch, staged, modified


# ── ANSI Colors ──
CYAN      = '\033[36m'
CYAN_B    = '\033[96m'    # Bright Cyan
GREEN     = '\033[32m'
GREEN_B   = '\033[92m'    # Bright Green
YELLOW    = '\033[33m'
YELLOW_B  = '\033[93m'    # Bright Yellow
RED       = '\033[31m'
GRAY      = '\033[90m'
MAGENTA   = '\033[35m'
MAGENTA_B = '\033[95m'    # Bright Magenta
BLUE      = '\033[34m'
BLUE_B    = '\033[94m'    # Bright Blue
WHITE     = '\033[37m'
RESET     = '\033[0m'


def main():
    raw = sys.stdin.read()
    data = json.loads(raw) if raw.strip() else {}

    # ── Extract all fields ──
    model = get(data, "model", "display_name", default="")
    ctx_size = get(data, "context_window", "context_window_size")
    agent = get(data, "agent", "name", default="")
    directory = get(data, "workspace", "current_dir", default="")
    cost_val = get(data, "cost", "total_cost_usd", default=0) or 0
    dur_ms = get(data, "cost", "total_duration_ms", default=0) or 0
    r5h = get(data, "rate_limits", "five_hour", "used_percentage")
    r7d = get(data, "rate_limits", "seven_day", "used_percentage")
    ctx_pct_raw = get(data, "context_window", "used_percentage", default=0) or 0
    ctx_pct = int(float(ctx_pct_raw))
    total_in = get(data, "context_window", "total_input_tokens", default=0) or 0
    total_out = get(data, "context_window", "total_output_tokens", default=0) or 0
    ctx_total = get(data, "context_window", "context_window_size", default=200000) or 200000
    session_id = get(data, "session_id", default="")

    # Cache
    usage = get(data, "context_window", "current_usage", default={}) or {}
    cache_create = usage.get("cache_creation_input_tokens", 0) or 0
    cache_read = usage.get("cache_read_input_tokens", 0) or 0
    input_tok = usage.get("input_tokens", 0) or 0
    denom = input_tok + cache_create + cache_read
    if denom > 0 and cache_read > 0:
        cache_pct = int((cache_read / denom) * 100)
    else:
        cache_pct = 0

    now = datetime.now()
    time_str = now.strftime("%H:%M")

    # Git
    cache_file = os.path.join(os.path.dirname(os.path.abspath(__file__)), "git-cache.txt")
    branch, staged, modified = git_info(cache_file)

    # ── Token usage bar (input tokens / context window) ──
    if ctx_total > 0:
        token_usage_pct = min(100, int((total_in / ctx_total) * 100))
    else:
        token_usage_pct = 0

    # ═══════════════════════════════════════════
    # Line 1: Model · Agent/Dir · Git
    # ═══════════════════════════════════════════
    line1_parts = []

    # 🤖 Model — Cyan
    if model:
        ctx_sz_str = f"[{fmt_ctx_sz(ctx_size)}]" if ctx_size else ""
        line1_parts.append(f"{CYAN_B}🤖 Model{RESET} {CYAN}{model}{ctx_sz_str}{RESET}")

    # 📁 Directory — full path with ~ for home, White
    if directory:
        home = os.path.expanduser("~")
        dir_full = directory.replace('\\', '/')
        if dir_full.startswith(home.replace('\\', '/')):
            dir_full = '~' + dir_full[len(home.replace('\\', '/')):]
        # Drive letter: /c/Users → C:/Users
        if dir_full.startswith('/') and len(dir_full) > 2 and dir_full[2] == '/':
            dir_full = dir_full[1].upper() + ':' + dir_full[2:]
    else:
        dir_full = '.'
    line1_parts.append(f"{WHITE}📁 {dir_full}{RESET}")

    # 🌿 Git — Green
    if branch:
        git_line = f"{GREEN_B}🌿 Git{RESET} {GREEN}{branch}{RESET}"
        try:
            if int(staged) > 0:
                git_line += f" {GREEN}+{staged}{RESET}"
        except Exception:
            pass
        try:
            if int(modified) > 0:
                git_line += f" {YELLOW}~{modified}{RESET}"
        except Exception:
            pass
        line1_parts.append(git_line)

    line1 = "  ".join(line1_parts)

    # ═══════════════════════════════════════════
    # Line 2: Rate · Cost · Duration · Time
    # ═══════════════════════════════════════════
    line2_parts = []

    # 🔄 Skills & Hooks count — Magenta
    import glob as _glob
    skills_dirs = set()
    for _d in [
        os.path.join(os.path.expanduser('~'), '.claude', 'skills'),
        os.path.join(os.path.expanduser('~'), '.claude', 'skills-custom'),
    ]:
        if os.path.isdir(_d):
            for _name in os.listdir(_d):
                _p = os.path.join(_d, _name)
                if os.path.isdir(_p) or _name.endswith('.md'):
                    skills_dirs.add(_name.rstrip('@'))
    skills_count = len(skills_dirs)

    hooks_count = 0
    try:
        _sp = os.path.join(os.path.expanduser('~'), '.claude', 'settings.json')
        with open(_sp) as _f:
            _s = json.load(_f)
        _h = _s.get('hooks', {}) or {}
        hooks_count = sum(len(v) for v in _h.values() if isinstance(v, list))
    except Exception:
        pass

    line2_parts.append(f"{MAGENTA_B}⚙️ Skills{RESET} {MAGENTA}{skills_count}{RESET}")
    line2_parts.append(f"{BLUE_B}🪝 Hooks{RESET} {BLUE}{hooks_count}{RESET}")

    # 💰 Cost — Bright Yellow
    cost_str = fmt_cost(cost_val)
    if cost_str:
        line2_parts.append(f"{YELLOW_B}💰 Cost{RESET} {YELLOW}{cost_str}{RESET}")

    # ⏳ Duration — Blue
    dur_str = fmt_dur(dur_ms)
    if dur_str:
        line2_parts.append(f"{RED}⏳ Elap{RESET} {RED}{dur_str}{RESET}")

    # 🕐 Time — Gray
    line2_parts.append(f"{GRAY}🕐 Time{RESET} {time_str}")

    line2 = "  ".join(line2_parts)

    # ═══════════════════════════════════════════
    # Line 3: Tokens · Tokens out · Cache
    # ═══════════════════════════════════════════
    line3_parts = []

    # 📥 Input tokens — Bright Cyan
    line3_parts.append(f"{CYAN_B}📥 TokIn{RESET} {CYAN}{fmt_tok(total_in)}t{RESET}")

    # 📤 Output tokens — Bright Magenta
    line3_parts.append(f"{MAGENTA_B}📤 TokOut{RESET} {MAGENTA}{total_out}{RESET}")

    # 💾 Cache — Bright Green
    line3_parts.append(f"{GREEN_B}💾 Cache{RESET} {GREEN}{cache_pct}%{RESET}")

    line3 = "  ".join(line3_parts)

    # ═══════════════════════════════════════════
    # Line 4: Context [bar] %
    # ═══════════════════════════════════════════
    ctx_bar = make_bar(ctx_pct, width=10)
    ctx_color = bar_color(ctx_pct)
    line4 = f"{WHITE}📊 ctx{RESET} {ctx_color}{ctx_bar}{RESET} {ctx_pct}%"

    # ═══════════════════════════════════════════
    # Line 5: Live Progress (▰▱) — animates while the assistant responds
    # ═══════════════════════════════════════════
    line5 = progress_line(session_id)

    # ── Output ──
    sys.stdout.write(line1 + "\n")
    sys.stdout.write(line2 + "\n")
    sys.stdout.write(line3 + "\n")
    sys.stdout.write(line4 + "\n")
    sys.stdout.write(line5 + "\n")


if __name__ == "__main__":
    main()
