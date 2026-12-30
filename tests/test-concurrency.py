"""Race real mx hook processes in two linked worktrees, with synthetic input."""
import argparse
from concurrent.futures import ThreadPoolExecutor
import json
from math import ceil
import os
from pathlib import Path
from statistics import median
import subprocess
from tempfile import TemporaryDirectory
from threading import Barrier
from time import perf_counter


def exercise(mx, root, workers, warm, shared):
    env = dict(PATH=os.environ["PATH"], HOME=str(root), CFFIXED_USER_HOME=str(root),
               MX_COORD_HOME=str(root / "state"), GIT_CONFIG_NOSYSTEM="1",
               GIT_CONFIG_GLOBAL=os.devnull)
    base, linked = root / "repo", root / "peer"

    def run(cwd, *args, data=None):
        return subprocess.run(args, cwd=cwd, env=env, input=data, text=True,
                              stdout=subprocess.PIPE, check=True, timeout=30).stdout

    run(root, "git", "init", "-q", base)
    run(base, "git", "-c", "user.name=Test", "-c", "user.email=test@example.org",
        "commit", "-qm", "Start", "--allow-empty")
    run(base, "git", "worktree", "add", "-q", "--detach", linked)
    ready = Barrier(workers, timeout=30)
    paths = ["src/login.ts" if shared else f"src/file-{i}.ts" for i in range(workers)]

    def hook(i, file=None, race=False):
        cwd, tool = (base, "claude") if i % 2 == 0 else (linked, "codex")
        event = dict(session_id=f"test-{i}", cwd=str(cwd), hook_event_name="SessionEnd")
        if file:
            event["hook_event_name"] = "PreToolUse"
            if tool == "claude":
                event.update(tool_name="Edit", tool_input={"file_path": str(cwd / file)})
            else:
                patch = f"*** Begin Patch\n*** Add File: {file}\n+example\n*** End Patch"
                event.update(tool_name="apply_patch", tool_input={"command": patch})
        data = json.dumps(event)
        if race:
            ready.wait()
        start = perf_counter()
        output = run(cwd, mx, "hook", tool, data=data)
        elapsed = (perf_counter() - start) * 1000
        if output:
            result = json.loads(output)["hookSpecificOutput"]
            if (set(result) != {"hookEventName", "additionalContext"}
                    or result["hookEventName"] != "PreToolUse" or not file
                    or file not in result["additionalContext"]):
                raise AssertionError(output)
        return bool(output), elapsed

    def members():
        return json.loads(run(base, mx, "who", "--json"))["members"]

    try:
        if warm:
            for i in range(2):
                cwd, tool = (base, "claude") if i == 0 else (linked, "codex")
                event = dict(session_id=f"test-{i}", cwd=str(cwd), hook_event_name="SessionStart")
                run(cwd, mx, "hook", tool, data=json.dumps(event))
            if len(members()) != 2:
                raise AssertionError("SessionStart failed")
        with ThreadPoolExecutor(max_workers=workers) as pool:
            results = list(pool.map(lambda i: hook(i, paths[i], True), range(workers)))
        warnings = sum(warned for warned, _ in results)
        times = sorted(ms for _, ms in results)
        captured = {m["id"]: m["paths"] for m in members()}
        expected = {f"test-{i}": [path] for i, path in enumerate(paths)}
        recorded = sum(captured.get(session) == files for session, files in expected.items())
        case = "Shared file" if shared else "Separate files"
        print(f"{case}: {workers} hooks, {recorded} claims, {warnings} warnings, "
              f"median {median(times):.1f} ms, p95 {times[ceil(.95 * workers)-1]:.1f} ms")
        # A dropped event also exits zero. Silence only counts if the claim reached SQLite.
        if captured != expected:
            raise AssertionError(f"{case}: missing or incorrect claims")
        if shared and warnings < workers - 1:
            raise AssertionError("Missing warnings under contention")
        if not shared and warnings:
            raise AssertionError("Separate files triggered a warning")
        if hook(workers, "src/other.ts")[0]:
            raise AssertionError("Unrelated edit warned")
        for i in range(workers + 1):
            hook(i)
        if members():
            raise AssertionError("SessionEnd left claims behind")
        for cwd in (base, linked):
            if run(cwd, "git", "status", "--porcelain"):
                raise AssertionError("Hook changed the checkout")
    finally:
        run(base, "git", "worktree", "remove", linked)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mx", type=Path)
    parser.add_argument("--workers", type=int, default=8, choices=range(2, 200), metavar="2..199")
    parser.add_argument("--warm", action="store_true", help="send SessionStart from both worktrees before timing edits")
    args = parser.parse_args()
    for shared_file in (False, True):
        with TemporaryDirectory() as folder:
            exercise(args.mx.resolve(), Path(folder).resolve(), args.workers, args.warm, shared_file)
