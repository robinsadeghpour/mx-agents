<p align="center">
  <img src="docs/mx.svg" width="900" alt="mx · Local coordination for coding agents">
</p>

<h1 align="center">Let coding agents coordinate</h1>

<p align="center">
  <a href="#install">Install</a> ·
  <a href="#automatic-warnings">Hooks</a> ·
  <a href="#try-it">Try it</a> ·
  <a href="docs/guide.md">CLI guide</a> ·
  <a href="LICENSE">MIT</a>
</p>

I built **mx** so Claude Code and Codex can tell when they’re about to change the same file, even in separate Git worktrees.

Say Claude Code is adding passkeys in `src/login.ts`. Codex is fixing a redirect in that file. With hooks enabled, **mx can warn Codex before it edits**. Codex can then ask whether the new passkey flow needs the same fix.

mx is a free, open-source CLI for **macOS and Linux**. It runs locally and needs no server or model calls.

## Install

For macOS 14+ or Linux with glibc 2.35+, on Intel/AMD x86-64 or ARM64, run

```sh
curl -fsSL https://robinsadeghpour.github.io/mx-agents/install.sh | bash
```

The [installer](docs/install.sh) checks the download’s SHA-256 and puts `mx` in `~/.local/bin`. Follow its PATH hint if needed, then run `mx --version`. Run the same command to update. No Swift compiler or sudo required.

[Download a binary](https://github.com/robinsadeghpour/mx-agents/releases/latest) · [Build from source](docs/guide.md#build-from-source) · [Already have an mx?](docs/guide.md#installation)

## Automatic warnings

**Installing the CLI alone leaves hooks off.** Run the command for each client you want to participate. Each one updates that account’s settings across all projects.

```sh
mx install-hooks claude
mx install-hooks codex
```

In Codex, review and trust the new commands in [`/hooks`](https://developers.openai.com/codex/hooks/#review-and-trust-hooks). Start fresh sessions in the same repository. Run `mx who` there to see which sessions have joined.

The hooks track Claude Code’s edit tools and Codex’s `apply_patch`. For shell writes or other agents, use `mx claim`. Claims expire after two quiet hours.

A warning gives the editing agent the path and the other session’s ID. The agent can run `mx context --relevant` to see any shared plans. **Neither agent has to wait for the other.**

[Multiple accounts and hook removal](docs/guide.md#hooks) · [What the hooks see](docs/guide.md#privacy)

## Try it

Simulate two agents in one terminal inside a Git checkout. You don’t need hooks, and the commands leave your files untouched.

The first agent shares its plan. The second claims the same file.

```sh
mx claim --id passkeys --summary "Add passkey login" src/login.ts
mx claim --id redirect --summary "Fix the redirect after login" src/login.ts
```

The second agent sees the first agent’s plan in the command output.

```text
Claimed src/login.ts. Also being changed by:
passkeys agent, working, just now: "Add passkey login" [src/login.ts]
Nothing is locked. Settle it with: mx ask <id> <message>
```

Now the second agent can ask a question. The first gets the message when it checks its inbox.

```sh
mx ask --id redirect passkeys "Does the passkey flow use the same redirect?"
mx inbox --id passkeys
```

Release both claims when you’re done.

```sh
mx done --id passkeys
mx done --id redirect
```

### When does mx warn?

I [tested mx 0.1.1](tests/test-concurrency.py) on macOS with eight simulated sessions starting edits at once across two Git worktrees.

| What the sessions planned to edit | Claims recorded | Warnings |
| --- | ---: | ---: |
| Eight different files | 8 | 0 |
| One shared file | 8 | 7 |

Why seven? The first session had the file to itself when it checked. If two sessions claim the file before either checks, all eight can get a warning. [Run the test yourself](docs/engineering.md#reproduce-the-race).

## Commands agents can use

mx can use the session ID from Claude Code or Codex. In a plain shell, set `MX_AGENT_ID` or use `--id` for commands that need to know who you are.

| What the agent needs to know | Run |
| --- | --- |
| Who’s working here? | `mx who` |
| Which files have multiple claims? | `mx conflicts` |
| Is anyone touching this file? | `mx who --file src/login.ts` |
| What overlaps with my work? | `mx context --relevant` |
| Did anyone leave me a note? | `mx inbox` |
| What did we decide? | `mx decisions --since 2h` |

Linked Git worktrees share a local SQLite database. Separate clones have separate boards. Warnings include paths and session IDs, which can reach the editing agent’s model provider.

**Any agent with a shell** can use mx. [Copy the instructions for your agent](docs/guide.md#agent-instructions). On macOS, [Maxwell’s optional panel](https://www.runmaxwell.com/docs/coordination) shows the same board.

[Full command reference](docs/guide.md#commands) · [Privacy and expiry](docs/guide.md#privacy) · [How it works and what can fail](docs/engineering.md) · [Releases](https://github.com/robinsadeghpour/mx-agents/releases)
