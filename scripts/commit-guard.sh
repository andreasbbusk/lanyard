#!/bin/sh
# Global pre-commit guard: blocks a commit when the author email belongs to the other account.
# Work email: global user.email. Personal email: user.email in ~/.gitconfig-personal.
WORK=$(git config --global user.email)
PERSONAL=$(git config -f "$HOME/.gitconfig-personal" user.email 2>/dev/null)
[ -n "$WORK" ] && [ -n "$PERSONAL" ] || exit 0                # not set up: nothing to compare
url=$(git remote get-url origin 2>/dev/null) || exit 0         # no remote: nothing to check
email=$(git var GIT_AUTHOR_IDENT | sed -E 's/.*<(.*)>.*/\1/')
case "$url" in
  git@github-personal:*) wrong=$WORK;     want=personal ;;
  *github.com*)          wrong=$PERSONAL; want=work ;;
  *) exit 0 ;;
esac
if [ "$email" = "$wrong" ]; then
  echo "lanyard: this repo pushes as $want ($url) but you are committing as $email. Commit blocked." >&2
  exit 1
fi
