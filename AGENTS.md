# Mental Menubar

A macOS menu bar app, in one Swift file, that lists the menu bar items hidden
under the notch and opens them. `README.md` explains how it works. Keep that
file current when behaviour changes.

## Where rules live

This file is the one set of rules for every agent. `CLAUDE.md` only imports
it, so never write rules there.

## Layout

- `Sources/main.swift`: the whole app. No Xcode project, no packages.
- `build.sh`: builds the universal app with `swiftc`, signs it, and with
  `--release` notarizes and zips it.
- `Resources/`: copied into the app bundle (`AppIcon.icns`, the menu bar glyph).
- `.github/workflows/release.yml`: a `v*` tag builds, notarizes and publishes.
- `scripts/ci/macos-keychain.sh`: the CI job's temporary signing keychain.

## Rules

- Commits: one plain line under 60 characters, saying what changed. No
  co-author or "generated with" lines. `.claude/settings.json` turns those off.
- Releases: bump `VERSION`, then push an annotated tag `v<version>` whose
  message is the release notes.
- Testing the app must not take the user's screen or focus. Use
  `MENTAL_MENUBAR_DEV_BACKGROUND=1`, which shows the panel off screen with no
  Dock icon, menu bar item or hotkey. Add `MENTAL_MENUBAR_DEV_SNAPSHOT=file.png`
  to draw the panel to a file. Pressing real items opens menus on the user's
  screen, so leave that to the user.
- Signing secrets come from the `ampliflare-secrets` skill. Never print them.
  The user runs any command that moves a secret into GitHub.
