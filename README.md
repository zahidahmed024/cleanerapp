<img src="Assets/AppIcon.png" width="128" alt="Cleaner app icon">

# Cleaner

A native macOS app that frees disk space. It finds app caches, large files, duplicate files and developer junk, lets you review everything, and moves only what you confirm to the Trash.

- **Safe by design.** Nothing is deleted. Items go to the Trash, where Finder's **Put Back** restores them.
- **Nothing happens without review.** You see every item, its size and its location before anything moves.
- **Fast.** The four scanners run in parallel. Duplicate detection reads most files not at all.

Built with Swift 6 and SwiftUI. Requires macOS 14 Sonoma or later.

---

## Contents

- [Features](#features)
- [Quick start](#quick-start)
- [Walkthrough](#walkthrough)
- [What each scan looks at](#what-each-scan-looks-at)
- [Safety rules](#safety-rules)
- [Settings](#settings)
- [Permissions](#permissions)
- [Project structure](#project-structure)
- [Development](#development)
- [Troubleshooting](#troubleshooting)
- [Known limitations](#known-limitations)

---

## Features

| Category | What it finds | Selected by default |
|---|---|---|
| **System Junk** | App caches in `~/Library/Caches` and log files in `~/Library/Logs`, one item per app | Yes |
| **Large & Old Files** | Files over a size limit (default 500 MB) in your home folder, optionally only ones you have not used for months | No, because these are your own files |
| **Duplicates** | Files with identical content in Downloads, Documents, Desktop, Pictures, Movies and Music | Every copy except the oldest |
| **Developer Junk** | Xcode DerivedData, device support files, simulator caches, Homebrew, CocoaPods, SwiftPM, Yarn, pip, npm and Gradle caches, and `node_modules` folders | Caches: yes. `node_modules`: no |

---

## Quick start

You need **Xcode 16** (or the Swift 6 toolchain) and **macOS 14+**. Run all commands from the project folder.

### Option 1: run it directly (fastest for trying it out)

```bash
swift run CleanerApp
```

The window opens with a Dock icon. Quit with **⌘Q** or by closing the window.

### Option 2: build a real `.app`

```bash
./scripts/bundle.sh
open build/CleanerApp.app
```

The script builds a release binary, wraps it in `build/CleanerApp.app` and signs it ad hoc. You can drag the app into `/Applications`.

### Option 3: open in Xcode

```bash
open Package.swift
```

Select the **CleanerApp** scheme and **My Mac**, then press **⌘R**.

### Run the tests

```bash
swift test
```

Expected result:

```
✔ Suite PathGuardTests passed
✔ Suite CleanerTests passed
✔ Suite DirectorySizerTests passed
✔ Suite SystemJunkScannerTests passed
✔ Suite DeveloperJunkScannerTests passed
✔ Suite LargeOldFilesScannerTests passed
✔ Suite DuplicateScannerTests passed
✔ Suite ScanSettingsTests passed
✔ Test run with 28 tests passed
```

The tests build throwaway folder trees in the temp directory. They never touch your real files or your Trash.

---

## Walkthrough

The screens below are text sketches of the real layout. All numbers and file names are examples.

### 1. Start a scan

The app opens on **Smart Scan**. Click **Start Scan** or press **Return**. To scan from any screen, press **⌘R**.

```
┌──────────────────┬──────────────────────────────────────────────────────────┐
│ ✨ Smart Scan     │                                              [⚙︎]        │
│                  │                         ✨                                │
│ CLEANUP          │              Free up space on your Mac                   │
│ 🗑 System Junk    │   Scan for caches, large files, duplicates and           │
│ 📦 Large & Old    │                  developer junk.                         │
│ 📄 Duplicates     │                   [ Start Scan ]                         │
│ 🔨 Developer Junk │                                                          │
│                  │  ┌───────────────────────┐ ┌───────────────────────┐     │
│                  │  │ 🗑 System Junk         │ │ 📦 Large & Old Files   │     │
│                  │  │ App caches and log... │ │ Big files in your...  │     │
│                  │  │ Not scanned yet       │ │ Not scanned yet       │     │
│                  │  └───────────────────────┘ └───────────────────────┘     │
│                  │  ┌───────────────────────┐ ┌───────────────────────┐     │
│                  │  │ 📄 Duplicates          │ │ 🔨 Developer Junk      │     │
│                  │  │ Not scanned yet       │ │ Not scanned yet       │     │
│                  │  └───────────────────────┘ └───────────────────────┘     │
└──────────────────┴──────────────────────────────────────────────────────────┘
```

### 2. Watch the scan

Each card shows live progress. Click **Stop Scan** or press **⌘.** to stop. Categories that already finished keep their results.

```
                    Scanning… 9.8 GB found
           Nothing is removed until you review and confirm.
                         [ Stop Scan ]

  ┌───────────────────────────┐ ┌───────────────────────────┐
  │ 🗑 System Junk     2.8 GB  │ │ 📦 Large & Old Files       │
  │ 45 items · 2.8 GB selected│ │ ◌ 41,500 files checked    │
  └───────────────────────────┘ └───────────────────────────┘
```

When all scans finish, the headline shows the total, for example **"18.1 GB can be cleaned"**. The sidebar shows the size found next to each category.

### 3. Review a category

Click a card or a sidebar entry. Each category opens as a sortable table:

```
 🔨 Developer Junk                                   10.2 GB    [ Move to Trash… ]
    Xcode build data, package caches and node_modules.   12 of 16 selected
 ──────────────────────────────────────────────────────────────────────────────
  ☑  Name             Kind                  Location               Last Used  Size ▼
  ☑  Caches           Simulator caches      ~/Library/Developer/…  Dec 2, 2026  6.5 GB
  ☑  caches           Gradle cache          ~/.gradle              Nov 28, 2026 2.9 GB
  ☐  node_modules     node_modules · web    ~/Projects/web         Oct 4, 2026  1.3 GB
  ☑  MyApp-abcxyz     Xcode DerivedData     ~/Library/Developer/…  Dec 10, 2026 812 MB
```

- **Check or uncheck** items with the box in the first column.
- **Sort** by clicking a column header (Name, Kind, Last Used, Size).
- **Double-click** a row to show it in Finder.
- **Right-click** rows for **Reveal in Finder**, **Select for Cleaning** and **Deselect**.
- Use the toolbar's **Selection** menu for **Select All** or **Select None**. Click **↻** to rescan only this category.

If macOS blocked access to a folder, a footer shows **"N locations could not be read"**. Click **Details** to see which ones.

### 4. Review duplicates

Duplicates are shown in groups of identical files. The oldest copy in each group is marked **Kept** and stays unselected.

```
 3 copies · 6.4 MB each                                          12.8 MB wasted
  ☐  report.pdf      ~/Documents/Work                 [Kept]  Mar 3, 2024   🔍
  ☑  report.pdf      ~/Downloads                              Jun 9, 2026   🔍
  ☑  report (1).pdf  ~/Downloads                              Jun 9, 2026   🔍
```

You cannot select every copy in a group: the checkbox of the last kept copy is disabled. **Select All** always keeps the oldest copy of each group.

### 5. Move items to the Trash

Click **Move to Trash…**. A sheet lists every selected item with its size:

```
 🗑  Move 12 items to the Trash?
     10.2 GB selected

 You can restore items from the Trash with Put Back. Disk space is freed
 when you empty the Trash. Tools rebuild these caches when they need them.

 ┌──────────────────────────────────────────────────────────┐
 │ ~/Library/Developer/CoreSimulator/Caches         6.5 GB  │
 │ ~/.gradle/caches                                 2.9 GB  │
 │ …                                                        │
 └──────────────────────────────────────────────────────────┘
                                   [ Cancel ]  [ Move to Trash ]
```

Before it moves each item, the app checks the item against the [safety rules](#safety-rules) again. Then a summary appears:

```
 ✅  Moved 12 items to the Trash
     10.2 GB will be freed when you empty the Trash.
                                                    [ Done ]
```

If some items could not be moved (for example, the file was already deleted or a rule refused it), they are listed with the reason.

### 6. Free the space, or undo

- **To free the space:** empty the Trash in Finder.
- **To undo:** open the Trash, select the item and choose **File › Put Back**.

Every action is also recorded in `~/Library/Logs/CleanerApp/cleaner.log`:

```
2026-12-15T13:45:02Z	TRASHED	6500000000	/Users/you/Library/Developer/CoreSimulator/Caches
2026-12-15T13:45:02Z	REFUSED	The item no longer exists.	/Users/you/Downloads/old.zip
```

### Keyboard shortcuts

| Shortcut | Action |
|---|---|
| **⌘R** | Scan everything |
| **⌘.** | Stop all scans |
| **⌘,** | Open Settings |
| **Return** | Start Scan (on the Smart Scan screen) |
| **Esc** | Cancel the confirmation sheet |

---

## What each scan looks at

### System Junk

- Each folder in `~/Library/Caches` and `~/Library/Logs` is one item, if it is at least 500 KB.
- Folders that Developer Junk owns (`Homebrew`, `CocoaPods`, `org.swift.swiftpm`, `Yarn`, `pip`) are left out, so nothing is counted twice. The app's own log folder is left out too.
- Apps rebuild their caches when they need them. An app may start a little slower the first time after cleaning.

### Large & Old Files

- Walks your home folder.
- Skips hidden folders, `~/Library`, `node_modules`, symlinks and the inside of packages such as `.app` bundles and Photos libraries.
- "Last used" is the later of the file's modification date and the date Spotlight last saw it opened.
- Sizes are space actually used on disk. iCloud files that are not downloaded use no space, so they do not appear.

### Duplicates

Files are compared in three stages, so most files are never read:

```mermaid
flowchart LR
    A[All files ≥ 1 MB] --> B[Group by size]
    B -->|2+ files with the same size| C[SHA-256 of first 64 KB]
    C -->|same prefix| D[SHA-256 of whole file]
    D -->|same hash| E[Duplicate group]
```

- Hard links are not counted as copies, because removing one frees no space.
- iCloud placeholders are skipped, because reading them would download them.
- Build output and dependency folders are skipped: `build`, `DerivedData`, `node_modules`, `Pods`, `Carthage`, and bundles (`.app`, `.framework`, `.xcframework`, `.bundle`, `.xcarchive`). Identical files there are normal, and removing one breaks the build.

### Developer Junk

| Location | Shown as |
|---|---|
| `~/Library/Developer/Xcode/DerivedData/*` | One item per project |
| `~/Library/Developer/Xcode/iOS DeviceSupport/*` | One item per iOS version |
| `~/Library/Developer/Xcode/watchOS DeviceSupport/*` | One item per watchOS version |
| `~/Library/Developer/CoreSimulator/Caches` | One item |
| `~/Library/Caches/Homebrew`, `CocoaPods`, `org.swift.swiftpm`, `Yarn`, `pip` | One item each |
| `~/.npm/_cacache`, `~/.gradle/caches` | One item each |
| `node_modules` in your project folders (up to 6 levels deep) | One item per project, not selected |

Xcode Archives are never touched, because you need them to read crash reports of shipped builds.

---

## Safety rules

The app checks every item with `PathGuard` right before it moves. The tests also check that every item a scanner returns passes its category's rules. An item is refused when any of these is true:

- It no longer exists.
- It is outside the folders its category may clean, or it is the scan folder itself.
- It is reached through a symlink that points outside those folders. Symlinks in parent folders are resolved first. Trashing a symlink itself removes only the link.
- It is inside a protected location:
  - System: `/System`, `/usr`, `/bin`, `/sbin`, `/Library`, `/Applications`, `/private/etc`, `/private/var/db`
  - Home: `~/Library/Keychains`, `Mobile Documents`, `Application Support`, `Containers`, `Group Containers`, `Preferences`, `Mail`, `Messages`, `CloudStorage`, `~/.ssh`, `~/.gnupg`
  - Any Photos library (`*.photoslibrary`)
- It is your home folder or one of its main folders (`Library`, `Desktop`, `Documents`, `Downloads`, `Pictures`, `Movies`, `Music`, `Applications`, `Developer`, `Public`) as a whole.

```mermaid
flowchart LR
    A[Selected item] --> B{PathGuard}
    B -->|passes| C[Move to Trash] --> D[Write TRASHED to log]
    B -->|refused| E[Report reason, leave file alone] --> F[Write REFUSED to log]
```

---

## Settings

Open **Settings…** from the app menu (**⌘,**) or click the gear on the Smart Scan screen. Changes apply to the next scan.

| Setting | Default |
|---|---|
| Large files: minimum size | 500 MB |
| Large files: not used for | Any time (choices: 3 months, 6 months, 1 year, 2 years) |
| Duplicates: ignore files smaller than | 1 MB |
| Duplicates: folders to search | Downloads, Documents, Desktop, Pictures, Movies, Music (those that exist) |
| Developer Junk: project folders searched for `node_modules` | Desktop, Documents, Developer, Projects, Code, dev, src, workspace, repos, GitHub (those that exist) |

Use **Add Folder…** and the **⊖** button to change the folder lists. **Restore Defaults** resets everything.

---

## Permissions

The app is not sandboxed, so it can read your Library folder directly.

- **Folder prompts.** The first time the app reads Desktop, Documents or Downloads, macOS asks for permission. Click **Allow**. With `swift run`, macOS asks on behalf of your terminal app instead.
- **Protected caches.** A few caches (for example Safari's) are protected by macOS. They appear under **"could not be read"**. To include them, add `CleanerApp.app` in **System Settings › Privacy & Security › Full Disk Access**. This is optional.

---

## Project structure

```
Package.swift                     Swift package: CleanerCore library, CleanerApp app, tests
Sources/
  CleanerCore/                    All scanning and cleaning logic. No UI code.
    Models/                       CleanableItem, ScanCategory, ScanProgress, DuplicateGroup
    Scanning/
      CleanupScanner.swift        Protocol every scanner implements
      DirectorySizer.swift        Disk usage of a folder tree (never follows symlinks)
      FileHasher.swift            Streaming SHA-256
      SystemJunkScanner.swift
      LargeOldFilesScanner.swift
      DuplicateScanner.swift
      DeveloperJunkScanner.swift
    Cleaning/
      PathGuard.swift             Safety rules
      Trasher.swift               Moves items to the Trash (replaceable in tests)
      Cleaner.swift               Checks, trashes, logs and reports
    Settings/ScanSettings.swift   Options, defaults, builds the scanners
  CleanerApp/                     SwiftUI app
    CleanerApp.swift              App entry, menus, Settings window
    AppModel.swift                App state: scans, selection, cleaning
    Views/                        Dashboard, category table, duplicates, confirm sheet, settings
Tests/CleanerCoreTests/           28 tests on temporary folder trees
Assets/                           AppIcon.png (1024 px) and AppIcon.icns
scripts/
  bundle.sh                       Builds build/CleanerApp.app with the icon
  render-icon.swift               Draws the app icon with CoreGraphics
  make-icon.sh                    Regenerates Assets/AppIcon.png and AppIcon.icns
```

---

## Development

### Add a new scan category

1. Add a case to `ScanCategory` with its title, summary and SF Symbol.
2. Create a type that conforms to `CleanupScanner`:
   - `pathGuard` returns the folders this category may clean.
   - `scan(progress:)` returns a `ScanResult`. Call `Task.checkCancellation()` in long loops so the **Stop** button works.
3. Return the new scanner from `ScanSettings.scanner(for:home:)`.
4. Give it a tint color in `Sources/CleanerApp/Formatting.swift`.
5. Add a test that runs the scanner on a `Fixture` tree, and check that every item it returns passes its own `pathGuard`.

### Change the app icon

The icon is drawn in code in `scripts/render-icon.swift` (colors, sparkle sizes and positions). After you edit it, run:

```bash
./scripts/make-icon.sh   # writes Assets/AppIcon.png and Assets/AppIcon.icns
./scripts/bundle.sh      # puts the new icon in build/CleanerApp.app
```

If the Dock still shows the old icon, quit the app and run `killall Dock`.

### Try a cleaner without touching files

`Cleaner.clean(_:dryRun:)` with `dryRun: true` runs every safety check and reports what would move, but moves nothing:

```swift
import CleanerCore

let settings = ScanSettings.defaults()
let scanner = settings.scanner(for: .developerJunk)
let result = try await scanner.scan { _ in }
let report = Cleaner(guards: [.developerJunk: scanner.pathGuard])
    .clean(result.items, dryRun: true)
print("\(report.trashed.count) items would move, \(report.failures.count) refused")
```

---

## Troubleshooting

| Problem | Fix |
|---|---|
| The window opens behind other windows after `swift run` | Click the Dock icon. Use `./scripts/bundle.sh` for a normal app. |
| "The app can't be opened" on another Mac | The app is signed ad hoc. Right-click the app, choose **Open**, then confirm. Or allow it in **System Settings › Privacy & Security**. |
| Some folders "could not be read" | macOS privacy protection. See [Permissions](#permissions). |
| Free disk space did not change after cleaning | Empty the Trash. Items stay in the Trash until then. |
| A category shows "Nothing to clean" | Nothing matched. Lower the limits in Settings, or add folders, then rescan. |

---

## Known limitations

- Disk space is freed only when you empty the Trash. The app does not empty it for you.
- Stopping a scan keeps finished categories, but the stopped categories show no partial results.
- Not sandboxed, so the app cannot be published on the Mac App Store as is.
- Simulator devices themselves (`CoreSimulator/Devices`) are not cleaned. Use `xcrun simctl delete unavailable` for those.
