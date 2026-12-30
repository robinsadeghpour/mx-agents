# What an mx warning means

Two sessions reported plans to edit overlapping paths in the same local Git repository. The editing agent decides what to do next. Neither session owns the file.

## Follow one edit

1. A client starts `mx hook claude` or `mx hook codex` with a JSON event on stdin. [HookPayload](../src/HookPayload.swift) selects the event, working directory and session ID. [HookEdit](../src/HookEdit.swift) extracts paths from supported tools. Prompts, patches and file contents stay out of SQLite.
2. [Workspace](../src/Workspace.swift) reads Git metadata to find the common Git directory without executing Git or repository programs. Linked worktrees share this directory. Independent clones have different ones.
3. Before an edit, [CoordinationHook](../src/CoordinationHook.swift) records the claim in a SQLite write transaction **before** checking other sessions. If two edits race and both claims succeed and stay active, the later reader can see the earlier claim. Both can get a warning. A folder claim covers files below it.
4. [HookAdvice](../src/HookAdvice.swift) returns `additionalContext` with paths from this edit and peer IDs. It omits free-form peer text and permission decisions. No overlap produces no output.
5. The post-edit event refreshes the claim. A session-end event drops that session’s claims. Individual claims also expire two hours after their last report, even in a session that stays active.

## Where the signal breaks down

- **Misses.** A shell redirect, an editor outside the client or a second clone can bypass the board. Two agents can duplicate effort in completely different files. Use `mx claim` for planned work.
- **Noise.** Two edits to unrelated functions can share a path. mx compares paths case-insensitively even on case-sensitive disks. A cancelled edit can leave a claim. Compare plans or run `mx done` when you finish.
- **Contention.** The hook allows SQLite to wait up to 300 ms per busy operation. This is not a deadline for the whole process. On error the hook returns success without advice. A missed hook is preferable to interrupting a coding session.
- **Trust.** The board is private to the OS user. Processes under the same account can impersonate sessions. Treat session IDs, filenames and CLI messages as untrusted. See [privacy and retention](guide.md#privacy).

[Database](../src/Database.swift) uses SQLite write-ahead logging where the [WAL-reset fix](https://sqlite.org/wal.html#the_wal_reset_bug) is known to be present. The Linux releases include a patched SQLite build. Other builds check the runtime version before enabling WAL. If the mode switch is unavailable, the hook can continue with the current journal mode.

With WAL, hook connections use `synchronous=NORMAL` so bursts of short-lived claims can share disk syncs. A power loss can discard recent hook events. Commands that write messages and decisions keep SQLite’s default synchronization. Keep the board on a local disk.

## Reproduce the race

From this checkout, with Git and Python 3 available, run

```sh
python3 tests/test-concurrency.py "$(command -v mx)"
```

Or [build from source](guide.md#build-from-source) and pass `build/mx` as the executable.

The [test](../tests/test-concurrency.py) starts eight mx processes at once with synthetic Claude Code and Codex events. It runs twice, each time with a fresh board and two linked worktrees in a disposable repository.

- **Separate files.** Each session names a different file. The test checks that all eight claims reached SQLite and no session got a warning.
- **Shared file.** All eight name `src/login.ts`. The test checks that all eight claims reached SQLite and at least seven sessions got a warning. All eight can get one if the first two claims land before either session checks for peers.

Both runs also check that a subsequent edit to an unrelated file stays quiet and session end clears the board. The test fails if any claim is missing, even if the hook returned success.

Use `--workers 24` for a larger burst. Add `--warm` to send `SessionStart` from both worktrees before timing edits, as a configured client normally would. On slow storage, initializing a fresh database during the burst can exceed the busy timeout and drop claims.

Timing includes process launch, SQLite work and reading the response. The result depends on storage, scheduling and SQLite version. It tests hook delivery under load. It cannot say whether an agent heeded the warning, avoided rework or saved CI time.

[CLI guide](guide.md) · [Run the full suite](guide.md#development) · [Release procedure](releasing.md)
