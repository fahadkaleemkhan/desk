#!/bin/bash
# desk — CLI for task management
#
# Usage:
#   desk new <slug> [-p P1|P2|P3] [-m auto|guided|collaborative|manual]
#   desk session [-d description]
#   desk board [--backlog]
#   desk help
#
set -euo pipefail

# --- env var guard ---
missing=()
[[ -z "${DESK_TASKS_PATH:-}" ]]    && missing+=("DESK_TASKS_PATH")
[[ -z "${DESK_SESSIONS_PATH:-}" ]] && missing+=("DESK_SESSIONS_PATH")
[[ -z "${DESK_HANDOFFS_PATH:-}" ]] && missing+=("DESK_HANDOFFS_PATH")

if [[ ${#missing[@]} -gt 0 ]]; then
    echo "ERROR: Required environment variables not set: ${missing[*]}"
    echo "Set them in .claude/settings.local.json under \"env\", or export them in your shell."
    exit 1
fi

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

usage() {
    cat <<'EOF'
desk — task CLI

Commands:
  desk new <slug> [flags]       Create a new task
  desk pick <id> [flags]        Pick up a task (set active + lock)
  desk done <id>                Mark a task as done
  desk session [flags]          Create a new session file
  desk board [--backlog]        Show the task board
  desk help                     Show this help

Flags for `new`:
  -p <priority>     P1 | P2 | P3          (default: P2)
  -m <mode>         auto | guided | collaborative | manual  (default: guided)

Flags for `pick`:
  -e <pid>          Executor PID to lock with (default: current PID)

Flags for `session`:
  -d <description>  Kebab-case description appended to filename

Examples:
  desk new fix-login-bug
  desk new add-export-csv -p P1
  desk pick t036
  desk pick t036 -e 12345
  desk done t036
  desk session -d redesigning-task-board
  desk board
  desk board --backlog
EOF
}

get_field() {
    local file="$1"
    local key="$2"
    awk -v k="$key" '
        /^---$/ { delim++; if (delim==2) exit; next }
        delim==1 && $0 ~ "^" k ":" {
            sub("^" k ":[ \t]*", "")
            gsub(/^[ \t]+|[ \t]+$/, "")
            print
            exit
        }
    ' "$file"
}

find_task_file() {
    local id="$1"
    local match
    match=$(ls "$DESK_TASKS_PATH"/${id}-*.md 2>/dev/null | head -1)
    if [[ -z "$match" ]]; then
        echo "ERROR: No task file found for $id" >&2
        return 1
    fi
    echo "$match"
}

set_field() {
    local file="$1" key="$2" value="$3"
    if [[ "$(uname)" == "Darwin" ]]; then
        sed -i '' "s|^${key}:.*|${key}: ${value}|" "$file"
    else
        sed -i "s|^${key}:.*|${key}: ${value}|" "$file"
    fi
}

make_display_name() {
    local title="$1"
    echo "$title" | tr '-' ' ' | awk '{for(i=1;i<=NF;i++) $i=toupper(substr($i,1,1)) tolower(substr($i,2)); print}'
}

format_execution_mode() {
    local level="$1"
    level=$(echo "$level" | awk -F' — ' '{print $1}')
    local icon
    case "$level" in
        auto)            icon="⚡" ;;
        guided)          icon="🧭" ;;
        collaborative)   icon="🤝" ;;
        manual)          icon="👤" ;;
        *)               icon="?" ;;
    esac
    echo "$icon"
}

# Cross-platform stat: modification time as epoch seconds
file_mtime() {
    if stat -f%m "$1" 2>/dev/null; then
        return
    fi
    stat -c%Y "$1" 2>/dev/null
}

# ---------------------------------------------------------------------------
# cmd_new — create a new task file
# ---------------------------------------------------------------------------

cmd_new() {
    if [[ $# -lt 1 ]]; then
        echo "Error: slug is required"
        echo "Usage: desk new <slug> [-p priority] [-m mode]"
        exit 1
    fi

    local slug="$1"; shift
    local priority="P2"
    local mode="guided"

    while [[ $# -gt 0 ]]; do
        case "$1" in
            -p) priority="${2:?'-p requires a value (P1|P2|P3)'}"; shift 2 ;;
            -m) mode="${2:?'-m requires a value (auto|guided|collaborative|manual)'}"; shift 2 ;;
            *)  echo "Unknown flag: $1"; exit 1 ;;
        esac
    done

    TASK_LOCK_DIR="/tmp/desk-task-create.lock"
    local lock_dir="$TASK_LOCK_DIR"

    # Acquire lock (mkdir is atomic on POSIX)
    local max_wait=10 waited=0
    while ! mkdir "$lock_dir" 2>/dev/null; do
        if [[ -d "$lock_dir" ]]; then
            local lock_age=$(( $(date +%s) - $(file_mtime "$lock_dir") ))
            if (( lock_age > 30 )); then
                echo "Removing stale lock (${lock_age}s old)"
                rmdir "$lock_dir" 2>/dev/null || true
                continue
            fi
        fi
        sleep 1
        waited=$((waited + 1))
        if (( waited >= max_wait )); then
            echo "ERROR: Could not acquire lock after ${max_wait}s."
            echo "To force: rmdir $lock_dir"
            exit 1
        fi
    done
    trap 'rmdir "$TASK_LOCK_DIR" 2>/dev/null; trap - EXIT' EXIT

    # Determine next ID
    local last_num
    last_num=$(ls "$DESK_TASKS_PATH"/t*.md 2>/dev/null \
        | sed 's/.*\/t0*//' \
        | sed 's/-.*//' \
        | sort -n \
        | tail -1)

    local next_num
    if [[ -z "$last_num" ]]; then
        next_num=1
    else
        next_num=$((last_num + 1))
    fi

    local next_id=$(printf "t%03d" "$next_num")
    local filename="${next_id}-${slug}.md"
    local filepath="${DESK_TASKS_PATH}/${filename}"

    if [[ -f "$filepath" ]]; then
        echo "ERROR: $filepath already exists!"
        exit 1
    fi

    cat > "$filepath" <<EOF
---
id: ${next_id}
title: ${slug}
status: planned
priority: ${priority}
depends_on:
dispatch:
executor_id:
execution_mode: ${mode}
context:
next:
started:
completed:
tags:
---

## Objective

_Fill in the task objective._
EOF

    echo "Created: ${filepath}"
    echo "ID: ${next_id}"
}

# ---------------------------------------------------------------------------
# cmd_session — create a new session file
# ---------------------------------------------------------------------------

cmd_session() {
    local desc=""

    while [[ $# -gt 0 ]]; do
        case "$1" in
            -d) desc="${2:?'-d requires a description'}"; shift 2 ;;
            *)  echo "Unknown flag: $1"; exit 1 ;;
        esac
    done

    # Cities ≤5 letters
    local cities=(tokyo dubai cairo oslo lima paris rome baku dakar accra lagos delhi kyoto seoul bogot doha suva apia malmo lhasa cusco aruba natal basra sirte poole hanoi hefei sochi kazan oaxac varna split ponta visby turku ghent bruges namur arlon brest dijon lyon nice brest nimes macon tours reims rouen sedan laval niort blois riom rodez digne albi tarbe arras melun evry caen tulle agen auch foix gap laon orbe olten emmen lucca siena parma lecco pavia padua terni rieti udine forli lodi aosta como prato bari lecce lucca nardo gaeta fondi ivrea biela cuneo fermo jesi)
    # Animals ≤5 letters
    local animals=(crane heron robin eagle finch viper moose bison goose otter raven swift trout perch shrew stoat quail grebe dingo skink gecko adder newt toad whelk squid prawn shrimp bass carp bream dace loach roach smelt sprat snipe pewit rook ruff dunlin)

    local city="${cities[$((RANDOM % ${#cities[@]}))]}"
    local animal="${animals[$((RANDOM % ${#animals[@]}))]}"

    # Determine next session number from existing s### files
    local last_num
    last_num=$(ls "$DESK_SESSIONS_PATH"/s*.md 2>/dev/null \
        | sed 's/.*\/s0*//' \
        | sed 's/_.*//' \
        | sort -n \
        | tail -1)

    if [[ -z "$last_num" ]]; then
        local next_num=1
    else
        local next_num=$((last_num + 1))
    fi

    local next_id=$(printf "s%03d" "$next_num")
    local codename="${city}_${animal}"

    if [[ -n "$desc" ]]; then
        local filename="${next_id}_${codename}_${desc}.md"
    else
        local filename="${next_id}_${codename}.md"
    fi

    local filepath="${DESK_SESSIONS_PATH}/${filename}"

    local now
    now=$(date +"%d-%m-%y %H:%M")

    cat > "$filepath" <<EOF
---
id: ${next_id}_${codename}
obj:
executor_id:
tasks:
started: ${now}
completed:
links:
---

EOF

    echo "Created: ${filepath}"
    echo "ID: ${next_id}_${codename}"
}

# ---------------------------------------------------------------------------
# cmd_board — render the task board
# ---------------------------------------------------------------------------

cmd_board() {
    local show_backlog=false
    if [[ "${1:-}" = "--backlog" ]]; then
        show_backlog=true
    fi

    if [ ! -d "$DESK_TASKS_PATH" ]; then
        echo "Tasks directory not found: $DESK_TASKS_PATH"
        exit 1
    fi

    print_task() {
        local file="$1"

        local id=$(get_field "$file" "id")
        local title=$(get_field "$file" "title")
        local autonomy=$(get_field "$file" "execution_mode")
        local status=$(get_field "$file" "status")
        local dispatch=$(get_field "$file" "dispatch")
        local executor_id=$(get_field "$file" "executor_id")

        local display=$(make_display_name "$title")
        local icon=$(format_execution_mode "$autonomy")

        # Lock indicator
        local lock_warn=""
        if [ -n "$executor_id" ]; then
            if ! kill -0 "$executor_id" 2>/dev/null; then
                lock_warn=" ⚠"
            fi
        fi

        # Build tag list
        local tags=""
        if [ "$status" = "active" ]; then
            tags=" \`active\`"
        fi
        if [ -n "$dispatch" ]; then
            tags="$tags \`$dispatch\`"
        fi

        printf -- "- %s · %s · %s%s%s\n" "$id" "$display" "$icon$lock_warn" "$tags"
    }

    print_priority_section() {
        local pri_label="$1"
        local pri_code="$2"

        local has_tasks=false
        for file in "$DESK_TASKS_PATH"/t*.md "$DESK_TASKS_PATH"/p*.md; do
            [ -f "$file" ] || continue
            local s=$(get_field "$file" "status")
            local p=$(get_field "$file" "priority")
            if [ "$p" = "$pri_code" ] && { [ "$s" = "active" ] || [ "$s" = "planned" ] || [ "$s" = "ready" ]; }; then
                has_tasks=true
                break
            fi
        done

        if ! $has_tasks; then
            return
        fi

        echo "## $pri_label"
        echo ""

        for file in $(ls "$DESK_TASKS_PATH"/t*.md "$DESK_TASKS_PATH"/p*.md 2>/dev/null | sort); do
            [ -f "$file" ] || continue

            local s=$(get_field "$file" "status")
            local p=$(get_field "$file" "priority")

            if [ "$p" != "$pri_code" ] || ! { [ "$s" = "active" ] || [ "$s" = "planned" ] || [ "$s" = "ready" ]; }; then
                continue
            fi

            print_task "$file"
        done

        echo ""
    }

    echo "# Task Board · $(date +%Y-%m-%d)"
    echo ""

    print_priority_section "P1" "P1"
    print_priority_section "P2" "P2"
    print_priority_section "P3" "P3"

    # Blocked section
    local has_blocked=false
    for file in "$DESK_TASKS_PATH"/t*.md "$DESK_TASKS_PATH"/p*.md; do
        [ -f "$file" ] || continue
        [ "$(get_field "$file" "status")" = "blocked" ] && has_blocked=true && break
    done

    if $has_blocked; then
        echo "## Blocked"
        echo ""
        for file in $(ls "$DESK_TASKS_PATH"/t*.md "$DESK_TASKS_PATH"/p*.md 2>/dev/null | sort); do
            [ -f "$file" ] || continue
            [ "$(get_field "$file" "status")" = "blocked" ] && print_task "$file"
        done
        echo ""
    fi

    # Backlog section (only with --backlog flag)
    if $show_backlog; then
        local has_backlog=false
        for file in "$DESK_TASKS_PATH"/t*.md "$DESK_TASKS_PATH"/p*.md; do
            [ -f "$file" ] || continue
            [ "$(get_field "$file" "status")" = "backlog" ] && has_backlog=true && break
        done

        if $has_backlog; then
            echo "## Backlog"
            echo ""
            for file in $(ls "$DESK_TASKS_PATH"/t*.md "$DESK_TASKS_PATH"/p*.md 2>/dev/null | sort); do
                [ -f "$file" ] || continue
                [ "$(get_field "$file" "status")" = "backlog" ] && print_task "$file"
            done
            echo ""
        fi
    fi

    # Done section
    echo "## Done"
    echo ""

    local done_count=0
    for file in $(ls "$DESK_TASKS_PATH"/t*.md "$DESK_TASKS_PATH"/p*.md 2>/dev/null | sort -r); do
        [ -f "$file" ] || continue
        [ "$(get_field "$file" "status")" = "done" ] || continue
        [ $done_count -ge 10 ] && break

        local id=$(get_field "$file" "id")
        local title=$(get_field "$file" "title")
        local completed=$(get_field "$file" "completed")
        local display=$(make_display_name "$title")

        printf -- "- %s · %s${completed:+ · %s}\n" "$id" "$display" "$completed"
        done_count=$((done_count + 1))
    done

    echo ""
    echo "---"
    echo "⚡ auto · 🧭 guided · 🤝 collaborative · 👤 manual"
}

# ---------------------------------------------------------------------------
# cmd_pick — pick up a task
# ---------------------------------------------------------------------------

cmd_pick() {
    if [[ $# -lt 1 ]]; then
        echo "Error: task ID is required"
        echo "Usage: desk pick <id> [-e executor_id]"
        exit 1
    fi

    local id="$1"; shift
    local executor_id="$$"

    while [[ $# -gt 0 ]]; do
        case "$1" in
            -e) executor_id="${2:?'-e requires a value'}"; shift 2 ;;
            *)  echo "Unknown flag: $1"; exit 1 ;;
        esac
    done

    local file
    file=$(find_task_file "$id") || exit 1

    local current_status
    current_status=$(get_field "$file" "status")
    local current_executor
    current_executor=$(get_field "$file" "executor_id")

    if [[ "$current_status" == "done" ]]; then
        echo "ERROR: $id is already done."
        exit 1
    fi

    if [[ -n "$current_executor" ]] && kill -0 "$current_executor" 2>/dev/null; then
        echo "ERROR: $id is locked by PID $current_executor (still running)."
        exit 1
    fi

    local now
    now=$(date +"%d-%m-%y %H:%M")

    set_field "$file" "status" "active"
    set_field "$file" "executor_id" "$executor_id"

    # Only set started if not already set
    local existing_started
    existing_started=$(get_field "$file" "started")
    if [[ -z "$existing_started" ]]; then
        set_field "$file" "started" "$now"
    fi

    local title
    title=$(get_field "$file" "title")
    echo "Picked up: $id — $(make_display_name "$title")"
    echo "Executor: $executor_id"
}

# ---------------------------------------------------------------------------
# cmd_done — mark a task as done
# ---------------------------------------------------------------------------

cmd_done() {
    if [[ $# -lt 1 ]]; then
        echo "Error: task ID is required"
        echo "Usage: desk done <id>"
        exit 1
    fi

    local id="$1"

    local file
    file=$(find_task_file "$id") || exit 1

    local current_status
    current_status=$(get_field "$file" "status")

    if [[ "$current_status" == "done" ]]; then
        echo "ERROR: $id is already done."
        exit 1
    fi

    local now
    now=$(date +"%d-%m-%y %H:%M")

    set_field "$file" "status" "done"
    set_field "$file" "executor_id" ""
    set_field "$file" "completed" "$now"

    local title
    title=$(get_field "$file" "title")
    echo "Done: $id — $(make_display_name "$title")"
    echo "Completed: $now"
}

# --- dispatch ---
if [[ $# -lt 1 ]]; then
    usage
    exit 1
fi

case "$1" in
    new)      shift; cmd_new "$@" ;;
    pick)     shift; cmd_pick "$@" ;;
    done)     shift; cmd_done "$@" ;;
    session)  shift; cmd_session "$@" ;;
    board)    shift; cmd_board "$@" ;;
    help|--help|-h) usage ;;
    *)        echo "Unknown command: $1"; usage; exit 1 ;;
esac
