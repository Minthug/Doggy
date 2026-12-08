#!/usr/bin/env python3
"""Prune timestamp backup directories after 72 hours, independently of backup success."""
import argparse
import datetime as dt
import fcntl
import os
from pathlib import Path
import re
import shutil
import time
from zoneinfo import ZoneInfo


def prune(root, now, apply=False):
    removed = []
    cutoff = now - 72 * 3600
    for path in sorted(root.iterdir()):
        if not re.fullmatch(r'\d{8}-\d{6}', path.name) or path.is_symlink() or not path.is_dir():
            continue
        try:
            created = dt.datetime.strptime(path.name, '%Y%m%d-%H%M%S').replace(tzinfo=ZoneInfo('Asia/Seoul')).timestamp()
        except ValueError:
            continue
        # A partial backup can be old too; its directory name is the creation time.
        if created <= cutoff:
            removed.append(path.name)
            if apply:
                shutil.rmtree(path)
    latest = root / 'latest'
    if apply and latest.is_symlink() and not latest.exists():
        latest.unlink()
    return removed


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--apply', action='store_true')
    args = parser.parse_args()
    root = Path('/var/backups/doggy')
    os.umask(0o077)
    with open('/run/lock/doggy-backup.lock', 'a') as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        for name in prune(root, time.time(), args.apply):
            print(('removed=' if args.apply else 'would_remove=') + name)


if __name__ == '__main__':
    main()
