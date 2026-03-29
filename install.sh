#!/bin/bash
# install.sh — Install desk CLI and Claude Code skill
set -euo pipefail

REPO_DIR="$(cd "$(dirname "$0")" && pwd)"
SKILL_DEST="$HOME/.claude/skills/desk"

echo "desk — installer"
echo ""

# --- Install skill + script to ~/.claude/skills/desk/ ---
mkdir -p "$SKILL_DEST"
cp "$REPO_DIR/desk.sh" "$SKILL_DEST/desk.sh"
cp "$REPO_DIR/SKILL.md" "$SKILL_DEST/SKILL.md"
chmod +x "$SKILL_DEST/desk.sh"

echo "Installed skill to $SKILL_DEST"

# --- Symlink to PATH ---
LINK_PATH="/usr/local/bin/desk"
if [[ -L "$LINK_PATH" || -f "$LINK_PATH" ]]; then
    echo "Note: $LINK_PATH already exists — skipping symlink."
    echo "  To update: ln -sf $SKILL_DEST/desk.sh $LINK_PATH"
else
    if ln -s "$SKILL_DEST/desk.sh" "$LINK_PATH" 2>/dev/null; then
        echo "Symlinked: $LINK_PATH -> $SKILL_DEST/desk.sh"
    else
        echo "Could not create symlink at $LINK_PATH (may need sudo)."
        echo "  Run: sudo ln -s $SKILL_DEST/desk.sh $LINK_PATH"
        echo "  Or add $SKILL_DEST to your PATH."
    fi
fi

echo ""

# --- Environment variables ---
echo "Required environment variables (set in .claude/settings.local.json under \"env\","
echo "or export in your shell profile):"
echo ""
echo "  DESK_TASKS_PATH      — directory for task .md files"
echo "  DESK_SESSIONS_PATH   — directory for session .md files"
echo "  DESK_HANDOFFS_PATH   — directory for handoff .md files"
echo ""
echo "Example for .claude/settings.local.json:"
echo ""
echo '  "env": {'
echo '    "DESK_TASKS_PATH": "/path/to/tasks",'
echo '    "DESK_SESSIONS_PATH": "/path/to/sessions",'
echo '    "DESK_HANDOFFS_PATH": "/path/to/handoffs"'
echo '  }'
echo ""

# --- Claude Code web support ---
if git rev-parse --git-dir > /dev/null 2>&1; then
    REPO_ROOT="$(git rev-parse --show-toplevel)"

    echo "Detected git repository at: $REPO_ROOT"
    read -rp "Add Claude Code web support (.claude/setup.sh)? [y/N] " answer

    if [[ "$answer" =~ ^[Yy]$ ]]; then
        SETUP_DIR="$REPO_ROOT/.claude"
        mkdir -p "$SETUP_DIR"

        cat > "$SETUP_DIR/setup.sh" <<'SETUP_EOF'
#!/bin/bash
# setup.sh — Claude Code web environment bootstrap
# Clones and installs desk so the /desk skill works in cloud environments.

set -euo pipefail

if command -v desk &> /dev/null; then
    echo "desk already installed, skipping."
    exit 0
fi

DESK_REPO="https://github.com/fahadkaleemkhan/desk.git"
DESK_DIR="$HOME/.local/share/desk"

git clone --depth 1 "$DESK_REPO" "$DESK_DIR" 2>/dev/null || {
    echo "Warning: Could not clone desk repo. /desk skill will not be available."
    exit 0
}

bash "$DESK_DIR/install.sh"
SETUP_EOF

        chmod +x "$SETUP_DIR/setup.sh"
        echo ""
        echo "Created: $SETUP_DIR/setup.sh"
        echo ""
        echo "NOTE: The setup.sh references a remote repo URL that you'll need to"
        echo "update once desk is hosted. Verification that Claude Code web actually"
        echo "picks up .claude/setup.sh is still needed — see README."
    fi
fi

echo ""
echo "Done. Run 'desk help' to get started."
