#!/bin/bash
# install.sh — Install desk CLI and Claude Code skill
#
# Two modes:
#   bash install.sh              Interactive — installs skill globally, then configures a project directory
#   bash install.sh <dir>        Configure a specific project directory (skip global install if already done)
#
set -euo pipefail

REPO_DIR="$(cd "$(dirname "$0")" && pwd)"
GLOBAL_SKILL_DEST="$HOME/.claude/skills/desk"

# ---------------------------------------------------------------------------
# Install skill globally (~/.claude/skills/desk/)
# ---------------------------------------------------------------------------

install_global() {
    mkdir -p "$GLOBAL_SKILL_DEST"
    cp "$REPO_DIR/desk.sh" "$GLOBAL_SKILL_DEST/desk.sh"
    cp "$REPO_DIR/SKILL.md" "$GLOBAL_SKILL_DEST/SKILL.md"
    chmod +x "$GLOBAL_SKILL_DEST/desk.sh"
    echo "Installed skill to $GLOBAL_SKILL_DEST"

    # Symlink to PATH
    local link_path="/usr/local/bin/desk"
    if [[ -L "$link_path" || -f "$link_path" ]]; then
        echo "Note: $link_path already exists — skipping symlink."
        echo "  To update: ln -sf $GLOBAL_SKILL_DEST/desk.sh $link_path"
    else
        if ln -s "$GLOBAL_SKILL_DEST/desk.sh" "$link_path" 2>/dev/null; then
            echo "Symlinked: $link_path -> $GLOBAL_SKILL_DEST/desk.sh"
        else
            echo "Could not create symlink at $link_path (may need sudo)."
            echo "  Run: sudo ln -s $GLOBAL_SKILL_DEST/desk.sh $link_path"
            echo "  Or add $GLOBAL_SKILL_DEST to your PATH."
        fi
    fi
}

# ---------------------------------------------------------------------------
# Configure a project directory
# ---------------------------------------------------------------------------

configure_project() {
    local project_dir="$1"

    # Resolve to absolute path
    project_dir="$(cd "$project_dir" && pwd)"

    echo ""
    echo "Configuring desk for: $project_dir"

    # --- Prompt for subdirectory names ---
    read -rp "Tasks subdirectory name [tasks]: " tasks_name
    tasks_name="${tasks_name:-tasks}"

    read -rp "Sessions subdirectory name [sessions]: " sessions_name
    sessions_name="${sessions_name:-sessions}"

    read -rp "Handoffs subdirectory name [handoffs]: " handoffs_name
    handoffs_name="${handoffs_name:-handoffs}"

    local tasks_path="$project_dir/$tasks_name"
    local sessions_path="$project_dir/$sessions_name"
    local handoffs_path="$project_dir/$handoffs_name"

    # Create directories
    mkdir -p "$tasks_path" "$sessions_path" "$handoffs_path"
    echo ""
    echo "Created directories:"
    echo "  $tasks_path"
    echo "  $sessions_path"
    echo "  $handoffs_path"

    # --- Write env vars to .claude/settings.local.json ---
    local claude_dir="$project_dir/.claude"
    local settings_file="$claude_dir/settings.local.json"
    mkdir -p "$claude_dir"

    if [[ -f "$settings_file" ]]; then
        if command -v jq &> /dev/null; then
            local tmp_file
            tmp_file=$(mktemp)
            jq --arg t "$tasks_path" --arg s "$sessions_path" --arg h "$handoffs_path" \
                '.env = (.env // {}) + {DESK_TASKS_PATH: $t, DESK_SESSIONS_PATH: $s, DESK_HANDOFFS_PATH: $h}' \
                "$settings_file" > "$tmp_file" && mv "$tmp_file" "$settings_file"
            echo ""
            echo "Updated: $settings_file (merged desk env vars)"
        else
            echo ""
            echo "WARNING: $settings_file already exists and jq is not installed."
            echo "Add these manually under \"env\":"
            echo ""
            echo "  \"DESK_TASKS_PATH\": \"$tasks_path\","
            echo "  \"DESK_SESSIONS_PATH\": \"$sessions_path\","
            echo "  \"DESK_HANDOFFS_PATH\": \"$handoffs_path\""
        fi
    else
        cat > "$settings_file" <<SETTINGS_EOF
{
  "env": {
    "DESK_TASKS_PATH": "$tasks_path",
    "DESK_SESSIONS_PATH": "$sessions_path",
    "DESK_HANDOFFS_PATH": "$handoffs_path"
  }
}
SETTINGS_EOF
        echo ""
        echo "Created: $settings_file"
    fi

    # --- Install skill into project .claude/skills/desk/ ---
    local project_skill_dir="$claude_dir/skills/desk"
    mkdir -p "$project_skill_dir"
    cp "$REPO_DIR/desk.sh" "$project_skill_dir/desk.sh"
    cp "$REPO_DIR/SKILL.md" "$project_skill_dir/SKILL.md"
    chmod +x "$project_skill_dir/desk.sh"
    echo ""
    echo "Installed skill to $project_skill_dir"
    echo "  (This makes /desk work in Claude Code web for this project.)"
}

# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------

echo "desk — installer"
echo ""

# Install globally if not already present, or if running without args (fresh install)
if [[ ! -f "$GLOBAL_SKILL_DEST/desk.sh" ]] || [[ $# -eq 0 ]]; then
    install_global
    echo ""
fi

# Determine project directory
if [[ $# -ge 1 ]]; then
    if [[ ! -d "$1" ]]; then
        echo "ERROR: Directory does not exist: $1"
        exit 1
    fi
    configure_project "$1"
else
    read -rp "Configure a project directory now? [Y/n] " configure_answer
    if [[ ! "$configure_answer" =~ ^[Nn]$ ]]; then
        read -rp "Project directory path: " project_path
        if [[ -z "$project_path" ]]; then
            echo "No path provided, skipping."
        elif [[ ! -d "$project_path" ]]; then
            echo "ERROR: Directory does not exist: $project_path"
            exit 1
        else
            configure_project "$project_path"
        fi
    fi
fi

echo ""
echo "Done. Run 'desk help' to get started."
