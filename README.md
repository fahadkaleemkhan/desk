# desk

A plain-text task management CLI for use with [Claude Code](https://claude.ai/claude-code). Tasks and sessions are Markdown files with YAML frontmatter — no database, no server, just files.

## Install

```bash
git clone https://github.com/fahadkaleemkhan/desk.git
cd desk
bash install.sh
```

This copies `desk.sh` and `SKILL.md` to `~/.claude/skills/desk/` and optionally symlinks `desk` to `/usr/local/bin`.

## Configuration

desk requires three environment variables pointing to your task directories. Set them in your project's `.claude/settings.local.json`:

```json
{
  "env": {
    "DESK_TASKS_PATH": "/path/to/tasks",
    "DESK_SESSIONS_PATH": "/path/to/sessions",
    "DESK_HANDOFFS_PATH": "/path/to/handoffs"
  }
}
```

Or export them in your shell profile. Different projects can point to different directories.

## Usage

```
desk new <slug> [-p P1|P2|P3] [-m auto|guided|collaborative|manual]
desk session [-d description]
desk board [--backlog]
desk help
```

Inside Claude Code, invoke via the `/desk` skill — it reads `SKILL.md` for context on task workflows, session management, dispatch, and handoff conventions.

## Claude Code web

The installer can optionally generate a `.claude/setup.sh` in your current git repo. This file is intended to bootstrap desk in Claude Code's cloud environment so the `/desk` skill works there too.

**Caveat:** Whether Claude Code web actually executes `.claude/setup.sh` on environment start has not been verified yet. If you're using this, test it and update this section.

## How it works

- **Tasks** are `t###-slug.md` files with frontmatter (status, priority, execution mode, etc.)
- **Sessions** are `s###_city_animal.md` files — collaborative working documents between you and Claude
- **Board** renders a priority-grouped view of all open tasks
- IDs are auto-incremented with an atomic file lock to prevent collisions
