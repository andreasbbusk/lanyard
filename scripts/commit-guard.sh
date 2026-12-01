#!/bin/sh
# Global pre-commit guard: blocks a commit when the author email belongs to another Lanyard account.
# The repo's account is the one whose SSH host its origin goes through; https://github.com counts as github.com.

url=$(git remote get-url origin 2>/dev/null) || exit 0           # no remote: nothing to check
case "$url" in
  https://github.com/*) host=github.com ;;
  ssh://git@*) host=${url#ssh://git@}; host=${host%%/*} ;;
  git@*:*) host=${url#git@}; host=${host%%:*} ;;
  *) exit 0 ;;
esac

email_of() {  # the commit email of an account id
  identity=$(git config --global "lanyard-account.$1.identity")
  if [ -n "$identity" ]; then
    git config -f "$(eval echo "$identity")" user.email
  else
    git config --global user.email
  fi
}

author=$(git var GIT_AUTHOR_IDENT | sed -E 's/.*<(.*)>.*/\1/' | tr '[:upper:]' '[:lower:]')
mine="" ; owner_of_email=""
for id in $(git config --global --get-all lanyard.account); do
  email=$(email_of "$id" | tr '[:upper:]' '[:lower:]')
  if [ "$(git config --global "lanyard-account.$id.host")" = "$host" ]; then
    mine=$id
  elif [ -n "$email" ] && [ "$email" = "$author" ]; then
    owner_of_email=$id
  fi
done

[ -n "$mine" ] || exit 0                                         # repo isn't on any account
if [ -n "$owner_of_email" ]; then
  name=$(git config --global "lanyard-account.$owner_of_email.name")
  mine_name=$(git config --global "lanyard-account.$mine.name")
  echo "lanyard: this repo is on $mine_name ($url), but you're committing as $author, which is $name's email. Commit blocked." >&2
  exit 1
fi
