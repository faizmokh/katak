# Working on Katak

These instructions cover the Katak project. Read [README.md](README.md) for the product overview and build command.

## Product decisions

- Keep one active frog and at most one completion per local calendar day. Preserve unfinished tasks across midnight. Switching tasks must preserve the growth clock and rare encounter roll.
- Keep the Dock and the pond window as the primary surfaces. Use standard macOS controls, keyboard shortcuts, and toolbar behavior. Honor Reduce Motion in both surfaces.
- Keep previews in debug builds only, behind `#if DEBUG`. Treat them as temporary playback. They must never complete a task, reroll a boss, or write history. Skipping a real ending must leave the saved completion intact.
- Keep the seven-day pond separate from the full history. Never prune saved completions to match the visible flower count.

## Source map

| File | Responsibility |
| --- | --- |
| `Katak/Day.swift` | Codable task and bloom models, daily transitions, growth and rare rolls |
| `Katak/Katak.swift` | App scene, main-actor Store, persistence, playback, Dock refresh, pond and flowers |
| `Katak/Components.swift` | Shared colors, text sizes, spacing, motion, buttons, card, rows, list header, sheet layout |
| `Katak/Content.swift` | Task selection, queue, editor, menus, dialogs, history |
| `Katak/Art.swift` | Sprite cropping, composition, timing, Dock rendering |
| `Katak/Art/` | Bundled PNG atlases |
| `Katak/Info.plist`, `Katak/Katak.entitlements` | Sparkle feed and key, installer service, sandbox entitlements |
| `scripts/sparkle-key.sh` | Creates or imports the Sparkle key, writes the public key into the project |
| `scripts/release.sh` | Developer ID archive, notarization, zip, appcast in `docs/` |
| `Katak.xcodeproj/project.pbxproj` | Explicit source and resource membership, build and signing settings |

## Implementation notes

- Keep time-dependent business rules in `Day` and pass dates explicitly. Test boundary cases with fixed dates. Set `rare` directly in tests when a particular branch matters.
- Use `Store.commit` for persisted mutations. It applies a change to a copy, writes JSON atomically, and publishes the copy after success. Preserve the existing read-only fallback on decoding failure.
- Keep saved identifiers and stage indices stable. Provide decoding defaults or migration tests when changing the schema. Never run tests against the user’s real pond file.
- Preserve the order in `Art.names`. Indices 0–4 map to idle and eating sheets. Indices 5–9 map to boss sheets 0–4. History stores these indices, and several views use them for lookup.
- Atlases use 16 columns. Keep nearest-neighbor rendering. When changing artwork, check tile dimensions, frame counts, timing, and Dock crops together. The Xcode resource folder must retain the `Art/` subdirectory in the built bundle.
- Build interface pieces from `Components.swift`. Take colors, spacing, corners, and animations from its enums. Mint buttons are for actions that change the day, gray ones for closing or stepping back. Draw flowers on water only.
- The project lists Swift files explicitly. Add new app files to the Katak target and keep the standalone test entry points out of it. Place generated builds and test output under `.build/`.

## Verification

Run the relevant standalone checks below and build the app after code or project changes. Extend the standalone checks when changing the behavior they cover.

For UI or animation changes, verify the affected flow on macOS when possible. Use **… → Preview Endings** in a Debug build to check playback without changing saved history. Inspect the window and Dock for clipping, incorrect layering, and the transition back to idle. For task-flow changes, use disposable test data and check selection, switching, completion, undo, and persistence after relaunch.

Report what ran and which visual or interaction checks remain unverified. A successful render check alone cannot establish that a window or animation looks correct.

## Run the checks

The checks are standalone Swift programs. Run them from the project root.

```sh
mkdir -p .build/checks
swiftc Katak/Day.swift Tests/DayChecks.swift -o .build/checks/day
.build/checks/day
cp -R Katak/Art .build/checks/
swiftc Katak/Art.swift Tests/ArtChecks.swift -o .build/checks/art-test
(cd .build/checks && ./art-test)
```

The first program checks the daily task lifecycle and JSON round trip. The second renders 1,019 frames, checks dimensions, closed outlines in every pose, the swim lane, the seven Dock animations, the extended window art, all 32 looks, and the short pond reactions, and writes sample PNGs to `.build/checks/`. Inspect the samples for visual issues.

## Release

Katak ships outside the Mac App Store as a notarized Developer ID build that updates itself with Sparkle. Releases are zips on GitHub Releases. The feed is `docs/appcast.xml`, served by GitHub Pages from the `docs/` folder of `main` at `https://faizmokh.github.io/katak/appcast.xml`. That address is `SPARKLE_FEED_URL` in the project and is fixed in every released copy.

One-time setup:

1. Create a **Developer ID Application** certificate in your Apple Developer account and install it in the login keychain.
2. Store notarization credentials with `xcrun notarytool store-credentials katak-notary`.
3. Run `scripts/sparkle-key.sh --backup <file>`. It creates the Sparkle signing key in your login keychain if there is none, writes the public key into `SPARKLE_PUBLIC_ED_KEY`, and exports the private key to a file outside the repository. Losing the private key strands every installed copy unless the Developer ID signature still matches.
4. Enable GitHub Pages for [faizmokh/katak](https://github.com/faizmokh/katak) with `main` and `/docs` as the source.

For each release, pick a version and a build number higher than the last one. Sparkle compares build numbers.

```sh
TEAM_ID=XXXXXXXXXX scripts/release.sh 0.2.0 2
```

The script writes both numbers into the project, exports the archive with Developer ID signing for the app and Sparkle helpers, notarizes and staples the app, zips it to `.build/release/updates/`, and adds a signed entry to `docs/appcast.xml`. It sends the archive to Apple for notarization and prints the GitHub publishing commands. Push the tag and publish the zip before pushing the updated feed to main. To add release notes, place `Katak-0.2.0.md` beside the zip and rerun `generate_appcast`.

Katak stays sandboxed, so `Katak/Info.plist` enables Sparkle’s installer service and `Katak/Katak.entitlements` grants outgoing network access and the two Sparkle mach lookups. Do not sign with `--deep`.
