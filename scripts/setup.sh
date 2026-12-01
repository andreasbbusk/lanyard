#!/bin/sh
# One-time setup for a personal GitHub account next to your work one:
#   1. a personal SSH key and a `github-personal` host alias
#   2. a personal git identity that applies to repos with a `github-personal` remote
#   3. a commit guard that blocks the wrong account's email
#   4. Lanyard's settings, and optionally the app itself
# Safe to run again: every step keeps what is already there.
set -e
cd "$(dirname "$0")/.."
LANYARD_DIR=$(pwd)
GITHUB_ED25519=SHA256:+DiY3wvvV6TuJJhbpZisF/zLDA0zPMSvHdkr4UvCOqU  # docs.github.com/authentication/keeping-your-account-and-data-secure/githubs-ssh-key-fingerprints

step() { printf '\n\033[1m%s\033[0m\n' "$1"; }
ok()   { printf '  ✓ %s\n' "$1"; }
fail() { printf '  ✗ %s\n' "$1" >&2; exit 1; }
# ask "Question" "default" -> $reply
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
WORK_EMAIL=$(git config --global user.email || true)
[ -n "$WORK_EMAIL" ] || fail "Set your work identity first: git config --global user.name 'Your Name' && git config --global user.email you@work.com"
ok "Work commits as $WORK_EMAIL (global user.email)"

step "Your personal GitHub account"
PERSONAL_CONFIG="$HOME/.gitconfig-personal"
ask "GitHub username" "$(git config --global lanyard.personalOwner || true)"; OWNER=$reply
[ -n "$OWNER" ] || fail "A GitHub username is required."
ask "Name on personal commits" "$(git config -f "$PERSONAL_CONFIG" user.name 2>/dev/null || echo "$OWNER")"; NAME=$reply
ask "Email on personal commits (a GitHub noreply address keeps yours private)" \
  "$(git config -f "$PERSONAL_CONFIG" user.email 2>/dev/null || true)"; EMAIL=$reply
[ -n "$EMAIL" ] || fail "An email is required."
[ "$EMAIL" != "$WORK_EMAIL" ] || fail "The personal email must differ from the work email, or the guard can't tell them apart."
ask "Folders that hold your repos, separated by spaces" \
  "$(git config --global --get-all lanyard.root 2>/dev/null | tr '\n' ' ' | sed 's/ $//' || true)"
ROOTS=${reply:-"~/Developer ~/Documents/github"}
ask "Write work remotes as https or ssh" "$(git config --global lanyard.workRemote || echo https)"; WORK_REMOTE=$reply
case "$WORK_REMOTE" in https|ssh) ;; *) fail "Answer https or ssh." ;; esac

step "SSH key and alias"
mkdir -p "$HOME/.ssh" && chmod 700 "$HOME/.ssh"
touch "$HOME/.ssh/config" && chmod 600 "$HOME/.ssh/config"
if grep -qE '^Host[[:space:]]+github-personal([[:space:]]|$)' "$HOME/.ssh/config"; then
  KEY=$(awk '/^Host[[:space:]]+github-personal/{f=1;next} /^Host /{f=0} f&&/IdentityFile/{print $2; exit}' "$HOME/.ssh/config")
  KEY=$(eval echo "$KEY")
  ok "Host github-personal already in ~/.ssh/config (key $KEY)"
else
  KEY="$HOME/.ssh/id_ed25519_github_personal"
  if [ -f "$KEY" ]; then
    ok "Using existing key $KEY"
  else
    ssh-keygen -t ed25519 -C "$EMAIL" -f "$KEY"
    ok "Created $KEY"
  fi
  cat >> "$HOME/.ssh/config" <<EOF

# Personal GitHub account, added by Lanyard. Use git@github-personal:<owner>/<repo>.git
Host github-personal
  HostName github.com
  User git
  IdentityFile $KEY
  IdentitiesOnly yes
  AddKeysToAgent yes
  UseKeychain yes
EOF
  ok "Added Host github-personal to ~/.ssh/config"
fi
if ssh-keygen -F github.com -f "$HOME/.ssh/known_hosts" >/dev/null 2>&1; then
  ok "github.com is in known_hosts"
else
  line=$(ssh-keyscan -t ed25519 github.com 2>/dev/null)
  echo "$line" | ssh-keygen -lf - | grep -q "$GITHUB_ED25519" || fail "github.com's host key doesn't match GitHub's published fingerprint. Stopping."
  echo "$line" >> "$HOME/.ssh/known_hosts"
  ok "Added github.com to known_hosts (fingerprint checked)"
fi

step "Git identity, guard and Lanyard settings"
git config -f "$PERSONAL_CONFIG" user.name "$NAME"
git config -f "$PERSONAL_CONFIG" user.email "$EMAIL"
git config --global 'includeIf.hasconfig:remote.*.url:git@github-personal:*/**.path' "$PERSONAL_CONFIG"
ok "Repos with a github-personal remote commit as $NAME <$EMAIL>"
chmod +x "$LANYARD_DIR/scripts/commit-guard.sh"
git config --global hook.account-guard.command "$LANYARD_DIR/scripts/commit-guard.sh"
git config --global hook.account-guard.event pre-commit
ok "Commit guard on for every repo; it runs next to each repo's own hooks"
git config --global lanyard.personalOwner "$OWNER"
git config --global --unset-all lanyard.root 2>/dev/null || true
for root in $ROOTS; do git config --global --add lanyard.root "$root"; done
git config --global lanyard.workRemote "$WORK_REMOTE"
ok "Lanyard scans: $ROOTS"

step "Add the key to GitHub"
pbcopy < "$KEY.pub" 2>/dev/null && ok "Public key copied to the clipboard" || cat "$KEY.pub"
echo "  Signed in as $OWNER, paste it at https://github.com/settings/ssh/new"
echo "  Then check with: ssh -T git@github-personal   (expect: Hi $OWNER!)"

ask "Build and install Lanyard.app now? y/n" "y"
case "$reply" in y|Y|yes) "$LANYARD_DIR/scripts/build-app.sh" && open "$HOME/Applications/Lanyard.app" ;; esac
step "Done"
