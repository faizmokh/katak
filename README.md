# Katak

A native macOS to-do app for *eating the frog*: pick the one task you'd most like to avoid, and do it first.

A pixel frog lives in your Dock while that task is open. The longer you leave it, the bigger it grows. Finish the task to eat the frog and add a flower to your pond.

## Install

Katak requires macOS 26 or later. Download the latest zip from [GitHub Releases](https://github.com/faizmokh/katak/releases/latest), unzip it and drag Katak to Applications. Or install with Homebrew using [my tap](https://github.com/faizmokh/homebrew-tap).

```sh
brew install --cask faizmokh/tap/katak
```

## How it works

1. List the tasks you've been putting off.
2. Choose the one you dread most. That's today's frog.
3. Do it, then click **Eat the Frog**.

You get one frog a day. The sooner you eat it, the fuller the flower it leaves behind. Unfinished tasks stay in your queue for tomorrow.

Every task gets its own frog, and once in a while a rare boss shows up instead.

## Shortcuts

| Shortcut | Action |
| --- | --- |
| **⌘N** | New task |
| **⇧⌘H** | Pond history |
| **Return** | Eat the frog |
| **Esc** | Skip the animation |

## Privacy

Katak has no accounts, and your tasks stay on your Mac. It goes online only to check for updates.

## Build from source

Requires macOS 26 or later and Xcode with the macOS 26 SDK or newer.

Open `Katak.xcodeproj` in Xcode, select the **Katak** scheme, and press **⌘R**. Or build from the command line:

```sh
xcodebuild -project Katak.xcodeproj -scheme Katak -configuration Release -destination 'platform=macOS' -derivedDataPath .build build
open .build/Build/Products/Release/Katak.app
```

## Distribute outside the Mac App Store

Release builds use Sparkle for **Katak → Check for Updates…** and automatic checks with user consent. Debug builds leave the updater off.

1. In Xcode’s account settings, install a **Developer ID Application** certificate with its private key. Store notarization credentials locally with `xcrun notarytool store-credentials katak-notary`.
2. Keep a secure backup of the existing Sparkle key. See [release setup](AGENTS.md#release) for backup instructions. On a replacement Mac, use `scripts/sparkle-key.sh --import /path/to/backup` and confirm the public key stays unchanged.
3. In [GitHub Pages settings](https://github.com/faizmokh/katak/settings/pages), deploy from the `main` branch and `/docs` folder. Sign in with `gh auth login` for release uploads.
4. From a clean, up-to-date `main`, run `TEAM_ID=XXXXXXXXXX scripts/release.sh 0.2.0 2` with your team ID and an unused version and build. Increase both for each subsequent release. The script exports the archive with Developer ID signing for Katak and the embedded Sparkle helpers, submits the exported app to Apple for notarization and verifies the Sparkle signature on the stapled app’s zip.
5. Follow the printed commands in order. Verify the GitHub release zip downloads before pushing the feed to `main`. After Pages deploys, confirm [the update feed](https://faizmokh.github.io/katak/appcast.xml) returns XML and test **Check for Updates…** from an older signed copy in Applications on a test account.
6. In [the Homebrew tap](https://github.com/faizmokh/homebrew-tap), update `version` and `sha256` in `Casks/katak.rb` using the published zip’s version and SHA-256 digest. Run `brew fetch --cask faizmokh/tap/katak` from a machine with the updated tap before pushing the change.
