---
name: lanyard
description: Work in git repos on a Mac where Lanyard manages several GitHub accounts. Use when cloning a GitHub repo, moving a repo to another account, when push or pull fails with "Permission denied" or "Repository not found", when a commit is blocked by "lanyard:", or when commits went out with the wrong email.
---

# Lanyard

On this Mac, a repo's `origin` URL picks its GitHub account. The host in the remote picks the SSH key, and a git `includeIf` rule on that same host picks the commit name and email. Nothing global changes, so every fix here is a change to one repo's remote.

| Remote | Account |
|---|---|
| `https://github.com/owner/repo.git` or `git@github.com:owner/repo.git` | the default account: global `user.name` and `user.email` |
| `git@<alias>:owner/repo.git`, e.g. `git@github-acme:acme/api.git` | the account whose host is `<alias>` |

Always write alias remotes as `git@<alias>:owner/repo.git`. The identity rule matches that form only; an `ssh://` URL pushes with the right key but commits with the default email.

## Read the accounts

```sh
git config --global --get-all lanyard.account                  # account ids, in order
git config --global --get-regexp '^lanyard-account\.'          # each id's name, host, owner(s), identity file
git config --global lanyard.defaultRemote                      # "ssh": default-account remotes use git@github.com:
```

An account's `owner` values are the GitHub users and organisations whose repos belong on it, compared case-insensitively. An owner no account lists belongs on the default account (host `github.com`).

## Clone

1. Find the account that lists the repo's owner; ask the user when none does and the owner isn't obviously theirs.
2. Clone with that account's host: `git clone git@<host>:owner/repo.git`. For the default account, use `https://github.com/owner/repo.git`, or `git@github.com:owner/repo.git` when `lanyard.defaultRemote` is `ssh`.
3. Check: `git -C repo config user.email` prints that account's email.

## Move a repo to another account

```sh
git remote set-url origin git@<host>:owner/repo.git
git config user.email                                          # now the new account's email
```

Owner and repo name stay the same; only the host changes.

## Check a repo

```sh
git remote -v && git config --show-origin user.email           # account and where its email comes from
ssh -T git@<host>                                              # "Hi <user>!" names the GitHub user the key logs in as
```

**Push fails** with `Permission denied` or `Repository not found`: the remote's account can't see the repo. Move the repo to the account that can, then push again.

**Commit blocked** with `lanyard: this repo is on X …, but you're committing as …`: the commit guard caught an email from another account. Usually the remote is on the wrong account: move it, and the email follows. When the remote is right, the repo has its own `user.email` set; remove it with `git config --unset user.email`. Then commit again; the guard is the check that keeps history clean, so it stays on.

## Fix commits made with the wrong email

Only unpushed commits are rewritten; pushed history is shared and stays as it is.

1. Set the remote right first (above), so `git config user.email` is the email you want.
2. List unpushed commits: `git log HEAD --not --remotes --format='%h %ae %s'`. Note the oldest one with the wrong email.
3. Tell the user which commits will be rewritten and get their go-ahead.
4. Rewrite the author from that commit on, keeping content, messages and dates:

   ```sh
   git -c core.editor=true rebase --autostash --rebase-merges <oldest>^ \
     -x 'git commit --amend --no-edit --no-verify --allow-empty --author="$(git config user.name) <$(git config user.email)>"'
   ```

   Use `--root` in place of `<oldest>^` when the oldest is the first commit. If the rebase stops, `git rebase --abort` leaves the branch as it was.

The Lanyard menu bar app does the same with **Fix** on the repo's row.

## Limits

- **`gh` and other GitHub API tools** use their own login, not the remote. `gh auth status` shows which; `gh auth switch` changes it for every repo at once, so confirm with the user first.
- **A repo with no remote** commits as the default account. Add the remote before the first commit.
- **New accounts** are added in the app (Settings › Accounts › Add Account…), which writes the SSH key, host alias, identity file and `includeIf` rule together.
