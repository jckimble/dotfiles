#!/usr/bin/env python3
"""Allocate nonoverlapping ranges for an existing local user when absent."""
import fcntl
from pathlib import Path
import pwd
import subprocess
import sys

user = sys.argv[1]
uid = str(pwd.getpwnam(user).pw_uid)
with open("/run/lock/dotfiles-subids.lock", "w") as lock:
    fcntl.flock(lock, fcntl.LOCK_EX)
    for kind in ("uid", "gid"):
        path = Path("/etc/sub" + kind)
        entries = [line.split(":") for line in path.read_text().splitlines() if line and not line.startswith("#")] if path.exists() else []
        if any(name in (user, uid) and int(count) >= 65536 for name, start, count in entries):
            continue
        first = max([100000] + [int(start) + int(count) for name, start, count in entries])
        if first + 65535 > 600100000:
            raise RuntimeError("No subordinate ID range available")
        subprocess.run(["usermod", "--add-sub" + kind + "s", f"{first}-{first+65535}", user], check=True)
        print(f"Allocated subordinate {kind} range")
