<p align="center">
  <img src="docs/mx.svg" width="900" alt="mx · Local coordination for coding agents">
</p>

<h1 align="center">Who’s editing what?</h1>

<p align="center">
  <a href="#install">Install</a> ·
  <a href="#automatic-warnings">Hooks</a> ·
  <a href="#try-it">Try it</a> ·
  <a href="docs/guide.md">CLI guide</a> ·
  <a href="LICENSE">MIT</a>
</p>

Claude Code is adding passkeys in `src/login.ts`. Codex needs the same file to fix a redirect in another Git worktree. With hooks enabled, **mx can warn Codex before the edit**. If nobody else has claimed that file, mx stays quiet.

mx runs locally on **macOS and Linux**. No server, MCP setup, model calls or file locks.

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

[Multiple accounts and hook removal](docs/guide.md#hooks) · [What the hooks see](docs/guide.md#privacy)

## Try it

Simulate two agents in one terminal inside any Git checkout. No hooks needed. Claiming a path doesn’t create or edit the file.

```sh
mx claim --id passkeys src/login.ts
mx claim --id redirect src/login.ts
mx conflicts
```

You’ll see both session IDs in the output of `mx conflicts`.

```text
src/login.ts: passkeys, redirect
```

Release both claims when you’re done.

```sh
mx done --id passkeys
mx done --id redirect
```

## During a session

mx can use the session ID from Claude Code or Codex. In a plain shell, set `MX_AGENT_ID` or use `--id` for commands that need to know who you are.

| You want to know | Run |
| --- | --- |
| Who’s working here? | `mx who` |
| Is anyone touching this file? | `mx who --file src/login.ts` |
| What overlaps with my work? | `mx context --relevant` |
| Did anyone leave me a note? | `mx inbox` |
| What did we decide? | `mx decisions --since 2h` |

Linked Git worktrees share a local SQLite database. Separate clones have separate boards. Warnings include paths and session IDs, which can reach the editing agent’s model provider.

**Any agent with a shell** can use mx. [Copy the instructions for your agent](docs/guide.md#agent-instructions). On macOS, [Maxwell’s optional panel](https://www.runmaxwell.com/docs/coordination) shows the same board.

[Full command reference](docs/guide.md#commands) · [Privacy and expiry](docs/guide.md#privacy) · [How it works and what can fail](docs/engineering.md) · [Releases](https://github.com/robinsadeghpour/mx-agents/releases)
