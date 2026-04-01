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

    # --- Write env vars + permissions to .claude/settings.local.json ---
    local claude_dir="$project_dir/.claude"
    local settings_file="$claude_dir/settings.local.json"
    mkdir -p "$claude_dir"

    # Relative paths for permission rules (relative to project dir)
    local tasks_rel="${tasks_path#$project_dir/}"
    local sessions_rel="${sessions_path#$project_dir/}"
    local handoffs_rel="${handoffs_path#$project_dir/}"

    local desk_permissions=(
        "Bash(bash $GLOBAL_SKILL_DEST/desk.sh*)"
        "Read($tasks_rel/*)"
        "Edit($tasks_rel/*)"
        "Write($tasks_rel/*)"
        "Read($sessions_rel/*)"
        "Edit($sessions_rel/*)"
        "Write($sessions_rel/*)"
        "Read($handoffs_rel/*)"
        "Edit($handoffs_rel/*)"
        "Write($handoffs_rel/*)"
    )

    if [[ -f "$settings_file" ]]; then
        if command -v jq &> /dev/null; then
            local tmp_file
            tmp_file=$(mktemp)

            # Build JSON array of permissions
            local perms_json="[]"
            for perm in "${desk_permissions[@]}"; do
                perms_json=$(echo "$perms_json" | jq --arg p "$perm" '. + [$p]')
            done

            jq --arg t "$tasks_path" --arg s "$sessions_path" --arg h "$handoffs_path" \
               --argjson perms "$perms_json" \
                '.env = (.env // {}) + {DESK_TASKS_PATH: $t, DESK_SESSIONS_PATH: $s, DESK_HANDOFFS_PATH: $h}
                 | .permissions = (.permissions // {})
                 | .permissions.allow = ((.permissions.allow // []) + ($perms - (.permissions.allow // [])))' \
                "$settings_file" > "$tmp_file" && mv "$tmp_file" "$settings_file"
            echo ""
            echo "Updated: $settings_file (merged env vars + permissions)"
        else
            echo ""
            echo "WARNING: $settings_file already exists and jq is not installed."
            echo "Add these manually under \"env\":"
            echo "  \"DESK_TASKS_PATH\": \"$tasks_path\","
            echo "  \"DESK_SESSIONS_PATH\": \"$sessions_path\","
            echo "  \"DESK_HANDOFFS_PATH\": \"$handoffs_path\""
            echo ""
            echo "And these under \"permissions.allow\":"
            for perm in "${desk_permissions[@]}"; do
                echo "  \"$perm\""
            done
        fi
    else
        # Build permissions array for fresh file
        local perms_str=""
        for i in "${!desk_permissions[@]}"; do
            if [[ $i -gt 0 ]]; then perms_str+=","; fi
            perms_str+=$'\n'"      \"${desk_permissions[$i]}\""
        done

        cat > "$settings_file" <<SETTINGS_EOF
{
  "env": {
    "DESK_TASKS_PATH": "$tasks_path",
    "DESK_SESSIONS_PATH": "$sessions_path",
    "DESK_HANDOFFS_PATH": "$handoffs_path"
  },
  "permissions": {
    "allow": [$perms_str
    ]
  }
}
SETTINGS_EOF
        echo ""
        echo "Created: $settings_file"
    fi

    # --- Add env vars to shell profile ---
    local shell_rc=""
    if [[ -f "$HOME/.zshrc" ]]; then
        shell_rc="$HOME/.zshrc"
    elif [[ -f "$HOME/.bashrc" ]]; then
        shell_rc="$HOME/.bashrc"
    fi

    if [[ -n "$shell_rc" ]]; then
        # Remove any existing desk env block (between markers)
        if grep -q '# desk-begin' "$shell_rc" 2>/dev/null; then
            sed -i.bak '/^# desk-begin$/,/^# desk-end$/d' "$shell_rc" && rm -f "${shell_rc}.bak"
        fi

        cat >> "$shell_rc" <<SHELL_EOF

# desk-begin
export DESK_TASKS_PATH="$tasks_path"
export DESK_SESSIONS_PATH="$sessions_path"
export DESK_HANDOFFS_PATH="$handoffs_path"
# desk-end
SHELL_EOF
        echo ""
        echo "Added env vars to $shell_rc"
        echo "  Run 'source $shell_rc' or open a new terminal to apply."
    else
        echo ""
        echo "WARNING: Could not find .zshrc or .bashrc."
        echo "Add these exports to your shell profile:"
        echo "  export DESK_TASKS_PATH=\"$tasks_path\""
        echo "  export DESK_SESSIONS_PATH=\"$sessions_path\""
        echo "  export DESK_HANDOFFS_PATH=\"$handoffs_path\""
    fi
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
