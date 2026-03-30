# desk

A plain-text task management CLI for use with [Claude Code](https://claude.ai/claude-code). Tasks and sessions are Markdown files with YAML frontmatter — no database, no server, just files.

## Install

```bash
git clone https://github.com/fahadkaleemkhan/desk.git
cd desk
bash install.sh
```

This does two things:

1. **Global install** — copies `desk.sh` and `SKILL.md` to `~/.claude/skills/desk/`, optionally symlinks `desk` to `/usr/local/bin`
2. **Project setup** — prompts for a project directory, then:
   - Creates `tasks/`, `sessions/`, `handoffs/` subdirectories (names configurable)
   - Writes env vars to `<project>/.claude/settings.local.json`
   - Copies the skill into `<project>/.claude/skills/desk/` so it works on Claude Code web

To configure additional project directories later:

```bash
bash install.sh /path/to/project
```

## Configuration

desk requires three environment variables pointing to your task directories. The installer writes these to each project's `.claude/settings.local.json` automatically:

```json
{
  "env": {
    "DESK_TASKS_PATH": "/path/to/tasks",
    "DESK_SESSIONS_PATH": "/path/to/sessions",
    "DESK_HANDOFFS_PATH": "/path/to/handoffs"
  }
}
```

Different projects can point to different directories.

## Usage

```
desk new <slug> [-p P1|P2|P3] [-m auto|guided|collaborative|manual]
desk session [-d description]
desk board [--backlog]
desk help
```

Inside Claude Code, invoke via the `/desk` skill — it reads `SKILL.md` for context on task workflows, session management, dispatch, and handoff conventions.

## How it works

- **Tasks** are `t###-slug.md` files with frontmatter (status, priority, execution mode, etc.)
- **Sessions** are `s###_city_animal.md` files — collaborative working documents between you and Claude
- **Board** renders a priority-grouped view of all open tasks
- IDs are auto-incremented with an atomic file lock to prevent collisions
