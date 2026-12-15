# Changelog

Versions follow `MAJOR.MINOR.PATCH`: **minor** for new features, **patch** for fixes and small changes. The build number in brackets goes up on every `./scripts/bundle.sh` run.

## 0.2.0

- Version and build number shown at the bottom of the sidebar, and in the app's Info.plist (About window, Finder).
- `scripts/version.sh` to bump the version; `scripts/bundle.sh` raises the build number on every build.
- Earlier changes since 0.1.0, released together here:
  - New **App Leftovers** category: data of deleted apps, grouped by app maker.
  - New **Disk Space** view: folder sizes, open folders, trash what you pick.
  - Developer Junk finds project build folders: `.next`, `.nuxt`, `.svelte-kit`, Rust `target`, Flutter `build` and more.
  - App icon.
  - Fixed a crash when scrolling result lists after a scan.

## 0.1.0

- First version: Smart Scan with System Junk, Large & Old Files, Duplicates and Developer Junk. Everything goes to the Trash after review.
