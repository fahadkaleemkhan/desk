---
name: desk
description: Use when managing the task board, planning complex work, or running collaborative exercises — viewing tasks, picking up work, dispatching by keyword, creating sessions, or coordinating extended discussions.
---

# desk

Manages task files (one `.md` per task, YAML frontmatter) and session files.

Requires environment variables (set in `.claude/settings.local.json` under `env`, or exported in shell):
- `DESK_TASKS_PATH` — directory containing task files
- `DESK_SESSIONS_PATH` — directory containing session files
- `DESK_HANDOFFS_PATH` — directory containing handoff files

---

## CLI commands

All state-changing operations go through the CLI. Run via `bash ~/.claude/skills/desk/desk.sh <command>`.

| Command | What it does |
|---------|-------------|
| `desk new <slug> [-p P1\|P2\|P3] [-m mode]` | Create a new task (atomic ID assignment with lock) |
| `desk pick <id> [-e pid]` | Set task active, lock with executor PID (default: `$$`) |
| `desk done <id>` | Set task done, clear lock, stamp completion time |
| `desk session [-d description]` | Create a new session file with random codename |
| `desk board [--backlog]` | Render the task board |

---

## Task file format

```yaml
---
id: t029
title: short-action-title
status: planned        # backlog | planned | ready | active | done | blocked | shelved
priority: P2           # P1 critical · P2 important · P3 nice-to-have
depends_on:            # space-separated IDs — must be done first
dispatch:              # keyword for dispatch matching
executor_id:           # PID of locking session
execution_mode: auto   # auto | guided | collaborative | manual
context:               # key file/doc references
next:                  # first action for a fresh session. add path to handoff file if written
started:               # DD-MM-YY HH:mm
completed:             # DD-MM-YY HH:mm
tags:
---
```

### `execution_mode` values

| Mode | Icon | Who drives | Examples |
|------|------|-----------|----------|
| `auto` | ⚡ | Claude runs independently | Code reviews, synthesis, implementation from spec |
| `guided` | 🧭 | Claude works, user approves/directs | High-impact decisions, auth changes, feature design |
| `collaborative` | 🤝 | Both work together | Spec brainstorming, architecture decisions, complex trade-offs |
| `manual` | 👤 | User drives; Claude assists on request | External comms, permissions changes, conversations |

### Handoff files

Best practice: link a handoff file in the `next:` field so any fresh session can pick the task up cold. This is especially important for:
- All `auto` tasks — Claude should be able to start without asking questions
- `guided` tasks with clearly defined scope — reduces back-and-forth on pickup
- Any task that's been partially completed

Handoff files live in the directory specified by `DESK_HANDOFFS_PATH` and should contain: task ID + title, current state (branch, uncommitted changes), what remains, and a ready-to-use prompt with file paths and exact next steps.

---

## Session file

Create session files using `desk session [-d description]`. This auto-generates the `s###_city_animal` ID with random city/animal codenames and sequential numbering. Use the session file as a collaborative document with the user. Lengthy answers should be written to the session file rather than returned in the terminal; that way the user can also respond in the file with their notes and directives. Start with an empty `obj:` field; fill it in as the session objective becomes clear.

#### Session file format

```yaml
---
id: s029_dubai_heron                    # format: s###_<city>_<animal>
obj:                                    # objective; fill in as it becomes clear
executor_id:                            # PID of locking session (set by Claude on open)
tasks: t029, p032                       # list of tasks taken up
started:                                # DD-MM-YY HH:mm
completed:                              # DD-MM-YY HH:mm
links:                                  # paths of relevant docs
---

The remaining session file is for free-form notes. Claude and the user update as they see fit.
```

#### Resuming existing sessions

If the user mentions continuing/resuming prior work or you recognize this is a clear continuation, search recent session files for a match. If found:
- **Incomplete (no `completed:` timestamp) + unlocked (no `executor_id`)** — resume in same file, set your `executor_id`
- **Complete or locked** — create new session, add link to prior session in `links:`
- **No match** — create new session file with id, empty obj field

---

## Dispatch

To dispatch by keyword: find the first task where `dispatch:` matches the keyword and all `depends_on:` tasks have `status: done`, then pick it up with `desk pick`.
