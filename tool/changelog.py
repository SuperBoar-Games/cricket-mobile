#!/usr/bin/env python3
"""What a release says is new: the lines under Next in CHANGELOG.md.

changelog.py next [FOLDER [COMMIT]]           prints them, and fails when there are none
changelog.py release NAME [FOLDER [COMMIT]]   gives them the name of the release, in a commit on dev
"""
import datetime
import re
import subprocess
import sys

FILE = "CHANGELOG.md"
NEXT = "## Next\n"


def git(folder: str, *what: str, check: bool = True) -> subprocess.CompletedProcess:
    return subprocess.run(["git", "-C", folder, *what], check=check, text=True, stdout=subprocess.PIPE)


def split(text: str) -> tuple[str, list[str], str]:
    """What stands before the lines under Next, these lines, and what stands after them."""
    before, found, rest = text.partition(NEXT)
    if not found:
        sys.exit(f"{FILE} has no part called Next")
    end = re.search(r"^## ", rest, re.M)
    at = end.start() if end else len(rest)
    return before + NEXT, [line for line in rest[:at].splitlines() if line.strip()], rest[at:]


def coming(folder: str, commit: str) -> list[str]:
    shown = git(folder, "show", f"{commit}:{FILE}", check=False)
    lines = split(shown.stdout)[1] if shown.returncode == 0 else []
    return lines or sys.exit(f"Nothing under Next in {FILE} of {folder} at {commit}: say there what is new, by pull request to dev")


def named(text: str, name: str, lines: list[str]) -> str:
    """Lines that came to dev after the release was built stay under Next."""
    before, now, after = split(text)
    later = [line for line in now if line not in lines]
    title = name if re.match(r"\d{4}-", name) else f"{name} ({datetime.date.today()})"
    return "\n".join([before, *later, *([""] if later else []), f"## {title}", "", *lines, "", after])


def release(name: str, folder: str, commit: str) -> None:
    lines = coming(folder, commit)
    for _ in range(3):
        git(folder, "fetch", "--quiet", "origin", "dev")
        git(folder, "checkout", "--quiet", "--detach", "FETCH_HEAD")
        path = f"{folder}/{FILE}"
        with open(path, encoding="utf-8") as f:
            text = f.read()
        with open(path, "w", encoding="utf-8") as f:
            f.write(named(text, name, lines).rstrip("\n") + "\n")
        git(folder, "commit", "--quiet", "-m", f"{name} in the changelog", FILE)
        if git(folder, "push", "--quiet", "origin", "HEAD:refs/heads/dev", check=False).returncode == 0:
            return
    sys.exit(f"dev did not take the changelog of {name}")


match sys.argv[1:]:
    case ["next", *where] if len(where) < 3:
        print("\n".join(coming(*(where + [".", "HEAD"][len(where):]))))
    case ["release", name, *where] if len(where) < 3:
        release(name, *(where + [".", "HEAD"][len(where):]))
    case _:
        sys.exit(__doc__)
