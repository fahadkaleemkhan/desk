# Wishlist

Enhancement ideas for desk. Not prioritised — just a running list.

## Configuration

- **Customisable execution modes + icons** — Let users define their own modes (e.g. `review`, `pair`) and map them to icons via a config file, instead of hardcoding `auto/guided/collaborative/manual` and their emojis in the script.
- **Customisable display name replacements** — The old board renderer had project-specific title-case fixups (e.g. `Api → API`). Support user-defined replacement rules via config rather than baking them in.
- **Config file support** — `.deskrc` or `desk.toml` as an alternative/supplement to env vars. Could hold modes, icons, display rules, and default priority/mode.
- **Customisable task/session templates** — Let users provide their own frontmatter templates instead of the hardcoded ones.

## CLI commands

- **`desk pick <id>`** — Currently a Claude-side operation (reads SKILL.md and edits the file). Implement as a real CLI command: set status to active, set executor_id, set started timestamp.
- **`desk done <id>`** — Same — implement as CLI: set status to done, clear executor_id, set completed timestamp.
- **`desk dispatch <keyword>`** — Same — implement as CLI: find first task matching dispatch keyword with all deps done, pick it up.
- **`desk edit <id>`** — Open task file in `$EDITOR`.
- **`desk status <id>`** — Print a single task's frontmatter fields.

## Portability

- **Cross-platform stat** — `file_mtime()` helper exists but is only used for lock staleness. Verify it works on Linux (Alpine, Ubuntu) for Claude Code web environments.
- **Bash 3.2 compatibility** — macOS ships bash 3.2. Audit for bashisms that require 4+ (associative arrays, etc.). Current script should be fine but worth a check.
- **AI-agnostic skill definition** — SKILL.md is currently Claude Code-specific. Provide equivalent instruction files for other AI coding tools (Cursor rules, Windsurf, Copilot instructions, etc.) so desk works as a task layer across any AI-assisted workflow.

## Board rendering

- **Colour output** — Detect terminal and add ANSI colours to board output (priority headers, status tags).
- **Configurable done count** — Currently hardcoded to show last 10 done tasks. Make it a flag or config option.
- **JSON output** — `desk board --json` for programmatic consumption.

## Integrations

- **GitHub Projects sync** — Two-way sync between desk task files and a GitHub Projects board. Map frontmatter fields (status, priority) to project columns/fields. Could be a `desk sync gh` subcommand.
- **Todoist sync** — Push/pull tasks between desk and Todoist. Map priority levels, use labels for execution mode. `desk sync todoist`.
- **Generic webhook/API** — `desk hook` to fire a webhook on status changes (task created, picked, done), enabling integration with any external system.
