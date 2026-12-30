# Changelog

## Unreleased

- [Try coordination in one terminal](README.md#try-it) and [give agents instructions](docs/guide.md#agent-instructions) for sharing plans before they edit.

## 0.1.1 · 2026-12-30

- Install signed, notarized macOS binaries or Linux x86-64 and ARM64 binaries with a single command. The installer checks the download and leaves other copies of mx alone.
- Reduce dropped hook events on slow disks with SQLite write-ahead logging on supported builds. Add a concurrency test across two linked worktrees.
- Refuse to edit client settings containing duplicate JSON keys. Earlier versions could report success when the client ignored the new hooks.

## 0.1.0 · 2026-12-30

- See file and folder overlaps across linked Git worktrees on macOS and Linux.
- Claim paths, exchange notes and record decisions from any agent with a shell.
- Let Claude Code and Codex report edits and receive advisory warnings through optional hooks.
- Query a local SQLite board with plain text or JSON. Expire sessions and individual claims after two quiet hours.
