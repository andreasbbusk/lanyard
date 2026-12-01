#!/bin/sh
# One-time setup: checks git and your default identity, turns on the commit guard,
# then builds and opens Lanyard. Add your other accounts in Lanyard › Settings › Accounts.
# Safe to run again.
set -e
cd "$(dirname "$0")/.."
LANYARD_DIR=$(pwd)

step() { printf '\n\033[1m%s\033[0m\n' "$1"; }
ok()   { printf '  ✓ %s\n' "$1"; }
fail() { printf '  ✗ %s\n' "$1" >&2; exit 1; }
ask() {
  if [ -n "$2" ]; then printf '  %s [%s]: ' "$1" "$2"; else printf '  %s: ' "$1"; fi
  read -r reply || true
  [ -n "$reply" ] || reply=$2
}

step "Checking git"
tmp=$(mktemp -d)
git init -q "$tmp"
git -C "$tmp" -c hook.probe.command=true -c hook.probe.event=pre-commit hook list pre-commit 2>/dev/null | grep -q probe \
  || fail "This git ($(git --version)) can't run hooks from config. Install a newer git, e.g. 'brew install git'."
rm -rf "$tmp"
ok "$(git --version)"

step "Your default identity"
echo "  Repos on plain github.com commit with your global git identity."
ask "Name" "$(git config --global user.name || true)"; NAME=$reply
ask "Email" "$(git config --global user.email || true)"; EMAIL=$reply
[ -n "$NAME" ] && [ -n "$EMAIL" ] || fail "A name and an email are needed."
git config --global user.name "$NAME"
git config --global user.email "$EMAIL"
ok "Default commits as $NAME <$EMAIL>"

step "Commit guard"
chmod +x "$LANYARD_DIR/scripts/commit-guard.sh"
git config --global hook.account-guard.command "$LANYARD_DIR/scripts/commit-guard.sh"
git config --global hook.account-guard.event pre-commit
ok "Blocks commits made with another account's email, next to each repo's own hooks"

step "Lanyard"
"$LANYARD_DIR/scripts/build-app.sh"
open "$HOME/Applications/Lanyard.app"
ok "Running in the menu bar. Next: Settings › Accounts › Add Account… for each other GitHub account."
