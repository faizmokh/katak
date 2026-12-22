# Katak

Katak is a native macOS to-do app built around *Eat the Frog*. Pick one important task each day. A pixel frog grows in the Dock while that task is open. Finish it to add a flower to your pond.

Katak runs locally on macOS 26 or later. It uses SwiftUI and AppKit, with no external packages, accounts, or network services.

## Your first day

1. List up to three tasks in the pond window, then click **Pick a Frog** or press **Return**. Press **⌘N** or click **+** to add more at any time. A new row opens in **Up Next**. Press **Return** to add each task and **Esc** to close the row.
2. Click **Choose** beside the task you want to tackle first. The others stay in **Up Next**. If you list only one task, it becomes today’s frog right away.
3. Click **Eat the Frog** or press **Return** when you finish. The animation plays in the window and Dock. Press **Esc** to skip it. Skipping keeps the completion.
4. Use **Undo** to reopen today’s completed task. Open **Pond History** with the clock button or **⇧⌘H** to revisit earlier days.

To change priorities, expand **Up Next** and click a task. **Switch** and the task’s **…** menu appear as you point at it. Use the toolbar’s **…** menu to edit or delete the active task.

## How the frog grows

The clock starts when you first choose a task each day. Switching tasks keeps the clock running. At local midnight, unfinished tasks stay in the queue and you can choose a new frog.

| Elapsed time | Frog | Ending |
| --- | --- | --- |
| Under 2 hours | Tiny | A quick chopstick pickup |
| 2–4 hours | Small | A gentle squeeze |
| 4–6 hours | Chubby | Wiggling feet |
| 6–8 hours | Large | A slip and a second attempt |
| 8 hours or more | Absolute Unit | The chopsticks give up and a hand pulls the frog sideways |

On 5% of days with a chosen task, a rare boss replaces the Absolute Unit at eight hours. The five possibilities are Frog King, Ancient Toad, Demon Frog, Retired Frog, and Kaiju Frog.

**Try all ten endings** from **… → Preview Endings**. Previews leave your selection and history untouched. Animations are silent and respect macOS Reduce Motion. The dynamic Dock icon is active while Katak runs.

## Your pond and data

The pond shows today and the previous six calendar days. Hover over an earlier flower to see its task. Older completions remain in Pond History.

Katak saves the queue, selection, growth clock, and history in its app sandbox. The default file is `~/Library/Containers/app.katak.desktop/Data/Library/Application Support/Katak/pond.json`. Quit Katak before restoring a backup.

## Build and run

Use Xcode with a macOS 26 or newer SDK. Open [Katak.xcodeproj](Katak.xcodeproj), select the **Katak** scheme and **My Mac**, then press **⌘R**. Alternatively, run the following from the project root.

```sh
xcodebuild -project Katak.xcodeproj -scheme Katak -configuration Release -destination 'platform=macOS' -derivedDataPath .build build
open .build/Build/Products/Release/Katak.app
```

This produces a locally signed build. Distribution signing and notarization are separate steps.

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

The first program checks the daily task lifecycle and JSON round trip. The second renders 1,019 frames, checks dimensions and the extended window art, and writes sample PNGs to `.build/checks/`. Inspect the samples for visual issues. See [AGENTS.md](AGENTS.md) for the project structure and guidance on making changes.
