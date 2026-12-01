# Lanyard

Work and personal GitHub accounts on one Mac, decided per repo, visible in the menu bar.

## The problem

You have a work GitHub account and a personal one, and one laptop. Sooner or later one of these happens:

- A commit in your side project goes out with your work email, and now it shows up under your employer's name.
- `git push` to a personal repo fails with `Permission denied` or `Repository not found`, because git sent your work key.
- You log out of the work account to push something personal, and your editor, CLI tools and AI agents quietly lose their work login.

The usual advice is to switch accounts. That is the cause, not the fix. Switching is global: it changes every repo and every tool at once, and nothing reminds you to switch back.

The account is a property of the repo, not of the machine. A repo that belongs to you should always push and commit as you, whatever else is logged in.

## How Lanyard fixes it

The repo's `origin` URL decides everything. Nothing global ever changes.

| Remote | Pushes with | Commits as |
|---|---|---|
| `git@github-personal:you/repo.git` | your personal SSH key | your personal name and email |
| `https://github.com/org/repo.git` (or `git@github.com:`) | your normal work login | your global work identity |

Four small pieces make that work:

- **An SSH alias.** `github-personal` points at github.com with your personal key, so the remote picks the key.
- **A conditional git include.** Repos whose remote starts with `git@github-personal:` load `~/.gitconfig-personal`, so the remote picks the identity too.
- **A commit guard.** A global pre-commit hook blocks a commit whose email belongs to the other account. It runs next to each repo's own hooks, so Husky and friends keep working.
- **The menu bar app.** Every repo in your code folders, grouped by account, with a one-click flip. Under the hood a flip is `git remote set-url origin`.

![Lanyard's panel: two personal repos marked with an amber P, four work repos marked with a white W, and one work repo flagged as owned by the personal account](docs/panel.png)

## Setup

Needs macOS 15 or later on Apple silicon, Xcode or the Command Line Tools (`xcode-select --install`), and git with config-based hooks (Apple's git 2.54 works; otherwise `brew install git`). Your work identity should already be your global one (`git config --global user.email`).

```sh
git clone https://github.com/andreasbbusk/lanyard.git ~/Developer/lanyard
~/Developer/lanyard/scripts/setup.sh
```

The script asks five questions and then:

1. creates a personal SSH key and adds the `github-personal` alias to `~/.ssh/config`;
2. adds github.com to `known_hosts`, after checking its key against GitHub's published fingerprint;
3. writes `~/.gitconfig-personal` and the `includeIf` rule that loads it;
4. turns on the commit guard;
5. saves Lanyard's settings, and builds and opens the app if you want.

Everything it sets can be changed later in the app's settings.

It keeps whatever already exists, so it is safe to run again. Last step, by hand: paste the public key (it is on your clipboard) at [github.com/settings/ssh/new](https://github.com/settings/ssh/new) while signed in to your personal account, then check:

```sh
ssh -T git@github-personal   # Hi <your username>! You've successfully authenticated...
```

## Daily use

- **Clone a personal repo** with the alias: `git clone git@github-personal:you/repo.git`.
- **Move an existing repo** to the other account: click its letter. **W** re-lights as **P** and the row moves to the other section.
- **Check a repo** at a glance: amber **P** is personal, white **W** is work. Red text saying "owned by …" under the name means the owner doesn't match the account, for example your own repo set to work. The menu bar icon turns red when any visible repo has that problem.
- **Tidy the list:** hover a row and click the eye to hide it, or drag it by its row to reorder; the others make room as you go. Right-click for Move Up, Move Down, Show in Finder, Open on GitHub and Copy Remote URL. New repos appear at the top of their section.

From a terminal, `git remote -v && git config user.email` shows the same thing for the current repo.

## Settings

Open them from the panel's **Settings…** button or with ⌘, while the panel is open.

| Page | What you can change |
|---|---|
| Accounts | Personal GitHub username, name and email; work name and email; HTTPS or SSH for work remotes; the commit guard. Checks that the identity rule is installed and tests the personal SSH key against GitHub. |
| Appearance | Theme (system, dark or light), an LED colour per account, LED glow, density, branch names and header emails. A live preview shows the result. |
| Folders | The folders Lanyard scans, one level deep. |
| Repos | Show hidden repos again, reset the custom order, rescan. |
| General | Open at login, shortcuts, version. |

Everything is stored in git config, so the app, the commit guard and `setup.sh` always agree:

| Setting | Stored in |
|---|---|
| Personal username, folders, work remote style | `lanyard.personalOwner`, `lanyard.root` (repeated), `lanyard.workRemote` in `~/.gitconfig` |
| Personal name and email | `~/.gitconfig-personal` |
| Work name and email | `user.name`, `user.email` in `~/.gitconfig` |
| Commit guard | `hook.account-guard.command` and `.event` in `~/.gitconfig` |

Appearance, hidden repos and the custom order are per Mac and live in the app's preferences.

## Limits

- **Only GitHub, only `origin`.** Other hosts and other remote names are left alone.
- **Committing before adding a remote** uses your work identity, because there is no personal remote yet. Add the `github-personal` remote first.
- **GitHub API tools** (`gh`, PR integrations in editors and agents) use their own login and don't follow the remote. Pushing, pulling and committing do.
- **Saved order and hidden repos are keyed by folder path.** Renaming or moving a folder makes it a new repo to Lanyard.

## Develop

```sh
swift test                  # unit tests
./scripts/build-app.sh      # tests, release build, installs ~/Applications/Lanyard.app
```

| Path | What it holds |
|---|---|
| `Sources/LanyardCore` | Everything that isn't drawing: remotes, repos, scanning, git config (`Config`), and `RepoStore` (order and hiding). |
| `Sources/Lanyard` | The app: `Theme/` for colours and fonts, `Views/` for the menu bar panel, `Settings/` for the settings window. |
| `Tests/LanyardCoreTests` | Swift Testing suites for remote parsing, settings and the store. They write to throwaway config files, never your own. |
| `Support` | `Info.plist` and the bundled fonts. |
| `scripts` | Setup, the app build and the commit guard. |

`Lanyard --snapshot <prefix>` renders the panel to `<prefix>.png`, for checking a design change without opening the menu bar. `Lanyard --demo` runs on made-up repos, for screenshots like the one above.

## Uninstall

```sh
rm -rf ~/Applications/Lanyard.app
git config --global --unset hook.account-guard.command
git config --global --unset hook.account-guard.event
git config --global --remove-section lanyard
```

Keep the SSH alias and the `includeIf` rule if you still want per-repo accounts without the app; they work on their own.

## Licence

Lanyard is under the MIT License (`LICENSE`). The bundled fonts, Geist and Geist Mono by Vercel, are under the SIL Open Font License (`Support/Fonts/OFL.txt`).
