# Working on Katak

These instructions cover the Katak project. Read [README.md](README.md) for the product behavior, shortcuts, build command, and standalone checks.

## Product decisions

- Keep one active frog and at most one completion per local calendar day. Preserve unfinished tasks across midnight. Switching tasks must preserve the growth clock and rare encounter roll.
- Keep the Dock and the pond window as the primary surfaces. Use standard macOS controls, keyboard shortcuts, and toolbar behavior. Honor Reduce Motion in both surfaces.
- Treat previews as temporary playback. They must never complete a task, reroll a boss, or write history. Skipping a real ending must leave the saved completion intact.
- Keep the seven-day pond separate from the full history. Never prune saved completions to match the visible flower count.

## Source map

| File | Responsibility |
| --- | --- |
| `Katak/Day.swift` | Codable task and bloom models, daily transitions, growth and rare rolls |
| `Katak/Katak.swift` | App scene, main-actor Store, persistence, playback, Dock refresh, pond and flowers |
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
- The project lists Swift files explicitly. Add new app files to the Katak target and keep the standalone test entry points out of it. Place generated builds and test output under `.build/`.

## Verification

Run the relevant checks in the README and build the app after code or project changes. Extend the standalone checks when changing the behavior they cover.

For UI or animation changes, verify the affected flow on macOS when possible. Use **… → Preview Endings** to check playback without changing saved history. Inspect the window and Dock for clipping, incorrect layering, and the transition back to idle. For task-flow changes, use disposable test data and check selection, switching, completion, undo, and persistence after relaunch.

Report what ran and which visual or interaction checks remain unverified. A successful render check alone cannot establish that a window or animation looks correct.
