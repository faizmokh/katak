# Katak - Eat the Frog

Katak is a native macOS to-do app built around *Eat the Frog*. Pick the one task you’d most like to avoid each day and do it first. A pixel frog grows in the Dock while that task is open. Finish it to add a flower to your pond.

Katak runs locally on macOS 26 or later. It uses SwiftUI and AppKit, with no accounts or network services of its own. The only package is [Sparkle](https://sparkle-project.org), which checks for updates in release builds. Choose **Katak → Check for Updates…** to check by hand.

## Your first day

On an empty pond, Katak opens with a three-step intro: list what you’re putting off, pick one frog, and eat it to finish the day. Press **Esc** to skip it. Open **Help → How Katak Works** to see it again.

1. List up to three tasks you’ve been putting off in the pond window, then click **Pick a Frog** or press **Return**. Press **⌘N** or click **+** to add more at any time. A new row opens in **Up Next**. Press **Return** to add each task and **Esc** to close the row.
2. Click **Choose** beside the task you dread most. The others stay in **Up Next**. If you list only one task, it becomes today’s frog right away.
3. Click **Eat the Frog** or press **Return** when you finish. The animation plays in the window and Dock. Press **Esc** to skip it. Skipping keeps the completion.
4. Use **Undo** to reopen today’s completed task. Open **Pond History** with the clock button or **⇧⌘H** to revisit earlier days.

To change priorities, expand **Up Next** and click a task. **Switch** and the task’s **…** menu appear as you point at it. Use the toolbar’s **…** menu to edit or delete the active task.

## How the frog grows

The clock starts when you first choose a task each day. Switching tasks keeps the clock running. At local midnight, unfinished tasks stay in the queue and you can choose a new frog.

The longer you leave the frog, the harder it is to eat and the smaller the flower it leaves behind.

| Elapsed time | Frog | Ending | Flower |
| --- | --- | --- | --- |
| Under 2 hours | Tiny | A quick chopstick pickup | Full bloom with sparkles |
| 2–4 hours | Small | A gentle squeeze | Full bloom |
| 4–6 hours | Chubby | Wiggling feet | Half open |
| 6–8 hours | Large | A slip and a second attempt | Bud |
| 8 hours or more | Absolute Unit | The chopsticks give up and a hand pulls the frog sideways | Closed bud |

On 5% of days, a rare boss takes the frog’s place from the moment you choose a task, so you meet it whenever you finish. The five possibilities are Frog King, Ancient Toad, Demon Frog, Retired Frog, and Kaiju Frog. The clock still runs on a boss day and sets the flower in the same way. A boss does not play in the pond or grow in the Dock.

Each task also gets its own look. There are eight species: Pond Green, Dart Blue, Strawberry, Golden, Tomato, Lilac, Mud Toad, and Ghost. Each comes plain, spotted, striped, or two-tone. The look comes from the task itself, so a task keeps it when you switch away and back, after a relaunch, and after **Undo**. Rare bosses keep their own appearance.

**Try all ten endings** from **… → Preview Endings**. Previews use the current task’s look and leave your selection and history untouched. Animations are silent and respect macOS Reduce Motion. The dynamic Dock icon is active while Katak runs.

While idle, the frog occasionally plays in the pond and returns to the lily pad. Tiny skips across the surface, Small paddles in a curve, Chubby ducks underwater, Large takes a slow dive, and Absolute Unit makes a belly flop. Open **… → Preview Idle Animations → Pond to Lily Pad** to watch the current frog play without waiting for the idle cycle.

The pond also reacts to you. Click the frog or its lily pad and it hops. Click open water for a ripple. Point at **Eat the Frog** and the frog flinches. A newly chosen frog hops once, growth shows as sparkles in the window as well as the Dock, and **Undo** closes the flower before the frog returns. None of these change saved data, and all are off under Reduce Motion.

The Dock shows a close-up portrait of the frog on the pond’s color for the hour. It has no room for pond play, so while the frog swims in the window, the Dock frog does something of its own. It presses against the glass, peeks over the edge of the icon, looks around, or catches a fly. From 4 PM it also taps on the glass, and from 9 PM to 6 AM it dozes instead. When the frog grows a stage while Katak runs, the Dock marks it with a pop and sparkles. Open **… → Preview Dock Animations** to watch any of them.

## Your pond and data

The pond shows today and the previous six calendar days. Point at an earlier flower to see its task, or click it to open Pond History. Older completions remain in Pond History.

Katak saves the queue, selection, growth clock, and history in its app sandbox. The default file is `~/Library/Containers/app.katak.desktop/Data/Library/Application Support/Katak/pond.json`. Quit Katak before restoring a backup.

## Build and run

Use Xcode with a macOS 26 or newer SDK. Open [Katak.xcodeproj](Katak.xcodeproj), select the **Katak** scheme and **My Mac**, then press **⌘R**. Alternatively, run the following from the project root.

```sh
xcodebuild -project Katak.xcodeproj -scheme Katak -configuration Release -destination 'platform=macOS' -derivedDataPath .build build
open .build/Build/Products/Release/Katak.app
```

This produces a locally signed build. Its updater stays off because it carries no Sparkle key.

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

The script writes both numbers into the project, archives with Developer ID signing, notarizes and staples the app, zips it to `.build/release/updates/`, and adds a signed entry to `docs/appcast.xml`. It uploads nothing and prints the commands that publish the release. To add release notes, place `Katak-0.2.0.md` beside the zip and rerun `generate_appcast`.

Katak stays sandboxed, so `Katak/Info.plist` enables Sparkle’s installer service and `Katak/Katak.entitlements` grants outgoing network access and the two Sparkle mach lookups. Do not sign with `--deep`.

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

The first program checks the daily task lifecycle and JSON round trip. The second renders 1,019 frames, checks dimensions, closed outlines in every pose, the swim lane, the seven Dock animations, the extended window art, all 32 looks, and the short pond reactions, and writes sample PNGs to `.build/checks/`. Inspect the samples for visual issues. See [AGENTS.md](AGENTS.md) for the project structure and guidance on making changes.
