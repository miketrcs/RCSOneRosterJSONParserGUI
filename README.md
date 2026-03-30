# Canvas JSON Explorer

Parse, inspect, and explore the JSON export you download from Instructure Canvas for an Infinite Campus 1.2 OneRoster SIS integration, using a Swift CLI and a native macOS GUI.

## What JSON Is This?
This project is for a pretty niche export workflow.

The JSON file this app expects is the completed export you download from Instructure Canvas:
`Admin -> SIS Integration -> Completed -> pick a nightly run or the latest run -> click the completed job -> Download`

This is mainly useful if your SIS integration type in Canvas is `InfiniteCampus 1.2 OneRoster`.
It is not meant to be a general-purpose JSON viewer for arbitrary Canvas exports.

## License And Risk
- License: Apache-2.0. See [LICENSE](LICENSE).
- Use at your own risk. Review and validate the code before using it with live student or staff data.

## Project Structure
- `Sources/OneRosterParserCore/`: Shared parsing, typed models, indexing, search, caching, and inspection logic.
- `Sources/RCSOneRosterJSONParser/`: CLI entry point for parsing files and printing collection summaries or user-level results.
- `Sources/RCSOneRosterJSONParserGUI/`: Native macOS SwiftUI app for file loading, search, statistics, and drill-down detail views.
- `Fixtures/`: Sample OneRoster JSON fixtures used for local testing.
- `scripts/package_app.sh`: Build, sign, package, notarize, and staple the macOS GUI release artifacts.
- `VERSION`: Repository version source for packaged releases.

## Requirements
- macOS 14 or later
- Xcode 16.x command line tools or newer
- Swift 6.2 toolchain or newer

For signed/notarized distribution builds:
- Developer ID Application certificate
- Developer ID Installer certificate
- `xcrun notarytool` profile configured in the local keychain

## Platform Note
- The CLI and GUI were built and tested on macOS 14+.
- The packaged GUI installer targets `/Applications`.
- The app is designed around large normalized OneRoster JSON exports and keeps an in-memory index after import for faster repeated searches.
- The most common input is a JSON file downloaded from Canvas completed SIS integration jobs, not a hand-built or ad hoc JSON file.

## Features
- Parse standard manifest-style OneRoster JSON and normalized OneRoster exports.
- Search students, teachers, sections, and courses from the `Canvas JSON Explorer` GUI.
- Drill from a student into related courses, sections, terms, schools, and teachers.
- View the selected student's raw JSON record in the output pane.
- Reopen the same large file faster with optional local disk caching.
- Preserve user-adjusted window and split-view sizes between launches.

## Versioning
- Version source: `VERSION`
- Current version: `1.0.3`

Track release tags and packaged artifacts to the value in `VERSION`.

## Release Notes
### 1.0.3
- Renamed the GUI to `Canvas JSON Explorer`.
- Added clearer deleted-state wording such as `Has Deleted Schedule Entries` and `Has Deleted Enrollments`.
- Added in-app `Help` and `About` sheets with project-specific guidance and developer information.
- Improved search-scope responsiveness by precomputing deleted-state sets, avoiding automatic first-result loading on scope changes, and moving result refresh work off the main thread.

### 1.0.2
- Fixed a launch crash caused by recursive split-view autosave lookup in the window autosave helper.
- Rebuilt the signed and notarized installer package from the corrected GUI binary.

### 1.0.1
- Improved first-launch window sizing so the default layout opens closer to the intended three-column view.
- Preserved window frame and split-view sizing between launches.
- Refreshed the signed and notarized macOS installer package.

## Build
```bash
cd /path/to/CanvasJSONExplorer
swift build
swift test
```

Run the CLI:
```bash
cd /path/to/CanvasJSONExplorer
swift run RCSOneRosterJSONParser ./Fixtures/sample-oneroster.json
swift run RCSOneRosterJSONParser /path/to/normalized-export.json --user 6783851427
```

Run the GUI:
```bash
cd /path/to/CanvasJSONExplorer
swift run RCSOneRosterJSONParserGUI
```

## GUI Workflow
1. Launch `Canvas JSON Explorer`.
2. In Canvas, go to `Admin -> SIS Integration -> Completed`, open a completed nightly run or the latest run, and click `Download`.
3. In `Canvas JSON Explorer`, click `Open JSON` and choose that downloaded JSON file.
4. Review the dataset statistics in the left pane.
5. Search `Students`, `Teachers`, `Sections`, or `Courses`.
6. Click a result to inspect related records and raw JSON.

## Distribution
Current packaged artifacts are written to `dist/`:
- `dist/RCSOneRosterJSONParserGUI.app`: Signed macOS app bundle.
- `dist/RCSOneRosterJSONParserGUI.zip`: Zipped app bundle.
- `dist/RCSOneRosterJSONParserGUI-<version>.pkg`: Signed, notarized macOS installer package.
- `dist/RCSOneRosterJSONParserGUI-<version>.pkg.sha256`: SHA-256 checksum for the installer package.

Installer behavior:
- installs `RCSOneRosterJSONParserGUI.app` into `/Applications`

Build/package example:
```bash
cd /path/to/CanvasJSONExplorer
APP_SIGN_IDENTITY="Developer ID Application: Rutherford County Schools (S6PHL8CDV2)" \
PKG_SIGN_IDENTITY="Developer ID Installer: Rutherford County Schools (S6PHL8CDV2)" \
NOTARY_PROFILE="ACNOTARY" \
./scripts/package_app.sh
```

Checksum verification example:
```bash
cd /path/to/CanvasJSONExplorer
shasum -a 256 -c dist/RCSOneRosterJSONParserGUI-1.0.1.pkg.sha256
shasum -a 256 -c dist/RCSOneRosterJSONParserGUI-1.0.2.pkg.sha256
shasum -a 256 -c dist/RCSOneRosterJSONParserGUI-1.0.3.pkg.sha256
```

## GitHub Release Checklist
1. Confirm `VERSION` matches the intended release number.
2. Run `swift test` from the repository root.
3. Build and notarize the installer with `./scripts/package_app.sh`.
4. Verify the package with `pkgutil --check-signature dist/RCSOneRosterJSONParserGUI-<version>.pkg`.
5. Validate the stapled ticket with `xcrun stapler validate dist/RCSOneRosterJSONParserGUI-<version>.pkg`.
6. Verify the checksum with `shasum -a 256 -c dist/RCSOneRosterJSONParserGUI-<version>.pkg.sha256`.
7. Create a Git tag that matches the release version.
8. Publish the `.pkg` and `.pkg.sha256` as GitHub release assets.
9. Copy the matching notes from the `Release Notes` section into the GitHub release description.
