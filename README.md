<h1 align="center">
  <img src="docs/agents.svg" width="900" alt="mx">
</h1>

<p align="center">
  <strong>A local coordination layer for parallel coding agents</strong>
</p>

<p align="center">
  <a href="#install">Install</a> ·
  <a href="#try-it">Try it</a> ·
  <a href="#agent-setup">Agent setup</a> ·
  <a href="#automatic-warnings">Optional hooks</a> ·
  <a href="docs/guide.md">CLI guide</a> ·
  <a href="LICENSE">MIT</a>
</p>

Two pull requests can pass CI and merge cleanly, yet leave you maintaining two versions of the same code.

**Any coding agent with shell access can use mx.** Before editing, agents can share which files they plan to change across Git worktrees. If they claim the same file, they can compare plans and split the work.

mx is a local CLI backed by SQLite. It never locks your files or calls a model.

## Install

```sh
curl -fsSL https://robinsadeghpour.github.io/mx-agents/install.sh | bash
```

macOS 14+ or Linux with glibc 2.35+, on x86-64 or ARM64. The [installer](docs/install.sh) verifies the download and puts `mx` in `~/.local/bin`. Follow any PATH instructions, then run `mx --version`. Rerun the installer to update.

[Download a binary](https://github.com/robinsadeghpour/mx-agents/releases/latest) · [Build from source](docs/guide.md#build-from-source) · [Already have an mx?](docs/guide.md#installation)

## Try it

Suppose one agent is adding retries to uploads and another is adding retries to downloads. Both need to edit `src/client.ts`. Could they share one retry helper?

Run both sides in **one terminal** inside a Git checkout. The demo needs no hooks and leaves your files untouched.

```sh
mx claim --id upload --summary "Retry failed uploads" src/client.ts
mx claim --id download --summary "Retry failed downloads" src/client.ts
```

The second claim shows what the first agent plans to do.

```text
Claimed src/client.ts. Also being changed by:
upload agent, working, just now: "Retry failed uploads" [src/client.ts]
Nothing is locked. Settle it with: mx ask <id> <message>
```

They can use `mx ask` and `mx inbox` to decide who writes the helper and who tests it.

```sh
mx ask --id download upload "Can we share a retry helper?"
mx inbox --id upload
mx ask --id upload download "Yes. I’ll write it. Can you test both cases?"
mx inbox --id download
```

Release the claims when you’re done.

```sh
mx done --id upload
mx done --id download
```

## Agent setup

Give each session a unique ID. If mx can’t detect one, set `MX_AGENT_ID` in the agent’s environment or pass `--id` on each command, as in the demo.

Add these steps to your agent’s instructions. They work without hooks.

1. Before editing, run `mx context` and `mx claim --summary "short plan" -- <paths>`.
2. If a claim overlaps, compare plans. Use `mx ask` and `mx inbox` to coordinate as needed.
3. Run `mx done` when finished. Claims also expire two hours after their last update.

[All commands](docs/guide.md#commands) · [Session IDs and example instructions](docs/guide.md#agent-instructions)

## Automatic warnings

**Claude Code and Codex** also have optional hooks. Run the command for each client you use. Each command updates that account’s settings **across all projects**.

```sh
mx install-hooks claude
mx install-hooks codex
```

In Codex, review and trust the new commands in [`/hooks`](https://developers.openai.com/codex/hooks/#review-and-trust-hooks). Start fresh sessions in the same repository and run `mx who` to check that they’ve joined.

Before a supported edit, the hook claims the path. On overlap, it gives the editing agent the path and the other session’s ID. The agent can run `mx context --relevant` to read any shared plans. Neither agent has to wait.

Hooks cover Claude Code’s edit tools and Codex’s `apply_patch`. Use `mx claim` for shell writes and to share a summary.

[Multiple accounts and hook removal](docs/guide.md#hooks) · [What triggers a warning](docs/guide.md#what-triggers-a-warning)

## When does mx warn?

mx checks for overlapping **file and folder claims**. Independent edits in the same file can trigger a warning. Duplicate logic in unrelated files goes undetected.

In a [test with eight simulated sessions](tests/test-concurrency.py) across two Git worktrees, mx 0.1.1 on macOS recorded every claim.

| Files targeted | Claims recorded | Sessions warned |
| --- | ---: | ---: |
| Eight different files | 8 | 0 |
| One shared file | 8 | 7 |

The first session saw no other claims. If two claims arrive before either session checks, all eight can get a warning. We can count warnings. We haven’t measured how often they prevent duplicate work.

[Reproduce the test](docs/engineering.md#reproduce-the-race) · [How hooks work and what they can miss](docs/engineering.md)

## What stays local?

Linked worktrees share `~/.local/state/mx/coordination.sqlite`. Separate clones, machines and OS accounts don’t share claims. There’s no server to run.

Hooks discard prompts, file contents and patches. Warnings and command output can reach the agent’s model provider. Keep secrets out of plans and messages.

[Privacy and retention](docs/guide.md#privacy) · [Run the tests](docs/guide.md#development) · [Maxwell on macOS](docs/guide.md#maxwell-on-macos) · [Releases](https://github.com/robinsadeghpour/mx-agents/releases)
