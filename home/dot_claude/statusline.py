#!/usr/bin/env python3
# Claude Code status line. tmux already shows the session, windows, battery and clock.
import json
import os
import subprocess
import sys
import time

# Catppuccin Mocha
BLUE = "137;180;250"
GREEN = "166;227;161"
YELLOW = "249;226;175"
RED = "243;139;168"
DIM = "108;112;134"

LIMITS = (("five_hour", "5h", "%H:%M"), ("seven_day", "7d", "%a %H:%M"))


def paint(text, rgb):
    return f"\033[38;2;{rgb}m{text}\033[0m"


def usage(label, percent, resets_at=None, when=""):
    color = RED if percent >= 80 else YELLOW if percent >= 60 else GREEN
    text = f"{label} {paint(f'{percent:.0f}%', color)}"
    if percent >= 80 and resets_at:
        text += paint(f" until {time.strftime(when, time.localtime(resets_at))}", DIM)
    return text


def branch(directory):
    command = ["git", "--no-optional-locks", "-C", directory, "status", "--porcelain=v2", "--branch"]
    try:
        result = subprocess.run(command, capture_output=True, text=True, timeout=1)
    except (OSError, subprocess.TimeoutExpired):
        return ""
    if result.returncode:
        return ""
    lines = result.stdout.splitlines()
    name = next((line.split()[-1] for line in lines if line.startswith("# branch.head ")), "")
    return name + ("*" if any(not line.startswith("#") for line in lines) else "")


def status(data):
    model = data["model"]["display_name"]
    effort = (data.get("effort") or {}).get("level")
    parts = [paint(f"{model} {effort}" if effort else model, BLUE)]

    directory = data["workspace"]["current_dir"]
    place = os.path.basename(directory) or directory
    if name := branch(directory):
        place += " " + paint(name, GREEN)
    parts.append(place)

    context = (data.get("context_window") or {}).get("used_percentage")
    if context is not None:
        parts.append(usage("ctx", context))

    limits = data.get("rate_limits") or {}
    quota = [
        usage(label, window["used_percentage"], window.get("resets_at"), when)
        for key, label, when in LIMITS
        if (window := limits.get(key))
    ]
    if quota:
        parts.append(" · ".join(quota))
    return paint(" │ ", DIM).join(parts)


print(status(json.load(sys.stdin)))
