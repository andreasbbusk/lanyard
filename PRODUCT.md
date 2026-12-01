# Product: Lanyard

<!-- impeccable:product-schema 1 -->

## Platform

macos (native SwiftUI menu bar extra; not one of web/ios/android/adaptive)

## Users

Developers with a work and a personal GitHub account on the same Mac. They open the panel for a few seconds to check or flip which account a repo uses, usually between other tasks.

## Product Purpose

Shows every local GitHub repo and which account it pushes and commits as, and flips a repo between the two. Success: never committing or pushing as the wrong person, without ever switching accounts globally.

## Positioning

The account is decided per repo by its remote URL (`github-personal` SSH alias vs `github.com`), not by a global login. The panel is the visible face of that rule; nothing global changes when a repo is flipped.

## Operating Context

- Scans the folders in `lanyard.root` (default `~/Developer` and `~/Documents/github`) one level deep.
- Personal remotes use `git@github-personal:`; work remotes use HTTPS or SSH per `lanyard.workRemote`.
- Identity follows the remote through `includeIf hasconfig` in `~/.gitconfig`; a global pre-commit guard (`scripts/commit-guard.sh`) blocks the other account's email.
- Used next to editors, CLIs and AI agents that keep the work login.

## Capabilities and Constraints

- Flip a repo's account; show owner, branch, and an owner/account mismatch warning.
- Hide repos, reorder them, and see new ones at the top of their section.
- Context menu: Show in Finder, Open on GitHub, Copy Remote URL. Open at login, rescan, quit.
- Swift package: `LanyardCore` library, `Lanyard` SwiftUI app, Swift Testing suite. Built and bundled by `scripts/build-app.sh`; no Xcode project, no dependencies.

## Evidence on Hand

The user's real repo list; GitHub owner names from remote URLs.

## Product Principles

- Make the wrong account impossible to miss, the right one quiet.
- Per repo, never global.
- A glance, not a session: everything readable in two seconds.
- Setup in one script; no setting lives in the code.
