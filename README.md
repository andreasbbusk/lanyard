# Lanyard

Several GitHub accounts on one Mac, decided per repo, visible in the menu bar.

## The problem

You have more than one GitHub account on one laptop: work and personal, a client, an open-source identity. Sooner or later one of these happens:

- A commit in your side project goes out with your work email, and now it shows up under your employer's name.
- `git push` fails with `Permission denied` or `Repository not found`, because git sent the wrong account's key.
- You log out of one account to push for another, and your editor, CLI tools and AI agents quietly lose their login.

The usual advice is to switch accounts. That is the cause, not the fix. Switching is global: it changes every repo and every tool at once, and nothing reminds you to switch back.

The account is a property of the repo, not of the machine. A repo that belongs to a client should always push and commit as you-at-that-client, whatever else is logged in.

## How Lanyard fixes it

The repo's `origin` URL decides everything. Nothing global ever changes.

| Remote | Pushes with | Commits as |
|---|---|---|
| `https://github.com/org/repo.git` (or `git@github.com:`) | your normal login | your global identity: the **default** account |
| `git@github-personal:you/repo.git` | the Personal account's SSH key | Personal's name and email |
| `git@github-acme:acme/repo.git` | the Acme account's SSH key | Acme's name and email |

Four small pieces make that work, for as many accounts as you need:

- **An SSH alias per account.** `github-acme` points at github.com with Acme's key, so the remote picks the key.
- **A conditional git include per account.** Repos whose remote starts with `git@github-acme:` load `~/.gitconfig-acme`, so the remote picks the identity too.
- **A commit guard.** A global pre-commit hook blocks a commit whose email belongs to another account. It runs next to each repo's own hooks, so Husky and friends keep working.
- **The menu bar app.** Every repo in your code folders, in a section per account, with a one-click switch. Under the hood a switch is `git remote set-url origin`.

![Lanyard's panel: a section per account, each repo marked by its account's LED letter](docs/panel.png)

## Setup

Needs macOS 15 or later on Apple silicon, Xcode or the Command Line Tools (`xcode-select --install`), and git with config-based hooks (Apple's git 2.54 works; otherwise `brew install git`).

```sh
git clone https://github.com/andreasbbusk/lanyard.git ~/Developer/lanyard
~/Developer/lanyard/scripts/setup.sh
```

The script checks git, asks for your default identity (the one plain `github.com` repos use), turns on the commit guard, and builds and opens the app. It's safe to run again.

Then add each other account in **Settings › Accounts › Add Account…**. Give it a name, the GitHub username or organisation, and the name and email to commit with. Lanyard:

1. creates an SSH key for it and adds its host alias to `~/.ssh/config`;
2. adds github.com to `known_hosts`, after checking its key against GitHub's published fingerprint;
3. writes its identity file and the `includeIf` rule that loads it;
4. shows the public key with **Copy Key** and **Open GitHub**, then **Test** checks GitHub accepts it.

## Daily use

- **Clone onto the right account:** **Clone…** in the panel (⌘N), paste `owner/repo` or a GitHub URL, pick the account. It starts on the account that owns the repo.
- **Move an existing repo** to another account: click its letter. With two accounts it switches straight away; with more, pick from the menu. The row moves to that account's section and confirms which email it commits as now.
- **Check a repo** at a glance: each account has its own LED letter and colour. Red text under a name means trouble:
  - "acme belongs on Acme": the owner is claimed by another account than the repo is on.
  - "2 commits as you@work.com · Fix": unpushed commits were made with another account's email. **Fix** rewrites their author; pushed commits are never touched.
  The menu bar icon turns red when any visible repo has one of these.
- **Ask why:** right-click › **Why This Account?** shows the remote, the account, the SSH key ssh will use, and the file each commit name and email comes from.
- **Open the panel from anywhere:** ⌃⌥⌘L, changeable in Settings › General.
- **Tidy the list:** hover a row and click the eye to hide it, or drag it to reorder; the others make room as you go. New repos appear at the top of their section.

From a terminal, `git remote -v && git config --show-origin user.email` shows the same thing for the current repo.

## Coding agents

`skills/lanyard` is an agent skill. It teaches Claude Code, and other agents that read `SKILL.md` skills, to clone onto the right account, move a repo, read a blocked commit or a failed push, and fix wrong-email commits, all by the remote rather than by switching accounts. Link it into your skills folder, so `git pull` keeps it current:

```sh
mkdir -p ~/.claude/skills && ln -s ~/Developer/lanyard/skills/lanyard ~/.claude/skills/lanyard
```

## Settings

Open them from the panel's **Settings…** button or ⌘, while the panel is open.

| Page | What you can change |
|---|---|
| Accounts | Add, edit, reorder and remove accounts: name, letter, colour, commit name and email, GitHub owners, SSH test; HTTPS or SSH for the default account's remotes; the commit guard. |
| Appearance | Theme (system, dark or light), LED glow, density, branch names and header emails, with a live preview. |
| Folders | The folders Lanyard scans, one level deep. |
| Repos | Show hidden repos again, reset the custom order, rescan. |
| General | The global shortcut, open at login, version. |

Everything about accounts is stored in git config, so the app, the commit guard and `setup.sh` always agree:

| Setting | Stored in |
|---|---|
| Accounts, in order | `lanyard.account` (repeated) and `lanyard-account.<id>.*` in `~/.gitconfig` |
| Folders, default remote style | `lanyard.root` (repeated), `lanyard.defaultRemote` |
| Default account's name and email | `user.name`, `user.email` in `~/.gitconfig` |
| Another account's name and email | its identity file, e.g. `~/.gitconfig-acme` |
| Commit guard | `hook.account-guard.command` and `.event` |

Appearance, the shortcut, hidden repos and the custom order are per Mac and live in the app's preferences.

## Limits

- **Only GitHub, only `origin`.** Other hosts and other remote names are left alone.
- **Committing before adding a remote** uses your default identity, because no remote picks an account yet. Clone through Lanyard, or add the remote first.
- **GitHub API tools** (`gh`, PR integrations in editors and agents) use their own login and don't follow the remote. Pushing, pulling and committing do.
- **Saved order and hidden repos are keyed by folder path.** Renaming or moving a folder makes it a new repo to Lanyard.

## Develop

```sh
swift test                  # unit tests
./scripts/build-app.sh      # tests, release build, installs ~/Applications/Lanyard.app
```

| Path | What it holds |
|---|---|
| `Sources/LanyardCore` | Everything that isn't drawing: accounts and git config (`Config`), account setup, remotes, scanning, cloning, wrong-author commits, diagnosis, and `RepoStore`. |
| `Sources/Lanyard` | The app: the menu bar item, panel and settings window (AppKit hosting SwiftUI), the global hotkey, `Theme/`, `Views/` and `Settings/`. |
| `Tests/LanyardCoreTests` | Swift Testing suites. They use throwaway config files, home folders and repos, never your own. |
| `Support` | `Info.plist`, the app icon and the bundled fonts. |
| `scripts` | Setup, the app build, the commit guard and the app icon (`make-icon.swift`). |
| `skills/lanyard` | The agent skill. |

`Lanyard --snapshot <prefix>` renders the panel to `<prefix>.png`, for checking a design change without opening the menu bar. `Lanyard --demo` runs on made-up repos, for screenshots like the one above.

## Uninstall

```sh
rm -rf ~/Applications/Lanyard.app ~/.claude/skills/lanyard
git config --global --unset hook.account-guard.command
git config --global --unset hook.account-guard.event
for id in $(git config --global --get-all lanyard.account); do git config --global --remove-section "lanyard-account.$id"; done
git config --global --remove-section lanyard
```

Keep the SSH alias and the `includeIf` rule if you still want per-repo accounts without the app; they work on their own.

## Licence

Lanyard is under the MIT License (`LICENSE`). The bundled fonts, Geist and Geist Mono by Vercel, are under the SIL Open Font License (`Support/Fonts/OFL.txt`).
