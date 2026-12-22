---
title: Development
description: Build Gopeed Remote from source, run tests, and find your way around the codebase.
---

Gopeed Remote is a native SwiftUI app generated with XcodeGen. The committed Xcode project is produced from `project.yml`.

## Requirements

- macOS with Xcode for iOS 17.0+
- [XcodeGen](https://github.com/yonaskolb/XcodeGen): `brew install xcodegen`
- Optional: [SwiftLint](https://github.com/realm/SwiftLint) for `swiftlint lint --strict`

## Build from source

```bash
git clone https://github.com/petrleocompel/gopeed-remote-ios.git
cd gopeed-remote-ios
xcodegen --spec project.yml
open GopeedRemote.xcodeproj
```

Select the **GopeedRemote** scheme and run on an iPhone or iPad simulator.

### Signing overrides for forks

`project.yml` reads the development team from the `APPLE_TEAM_ID` environment variable:

```bash
export APPLE_TEAM_ID=YOURTEAMID
xcodegen --spec project.yml
```

To ship under your own identifier, change `PRODUCT_BUNDLE_IDENTIFIER` in `project.yml` (and the matching test bundle IDs), then regenerate the project.

Regenerate after every `project.yml` edit:

```bash
xcodegen --spec project.yml
```

## Lint

```bash
swiftlint lint --strict
```

The SwiftLint config covers `App/`, `Domain/`, `Networking/`, `Features/`, `GopeedRemoteTests/`, and `UITests/`.

## Tests

Unit tests live in the `GopeedRemoteTests` target. UI smoke tests live in `GopeedRemoteUITests` as `SmokeUITests`.

```bash
xcodebuild test \
  -scheme GopeedRemote \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  -only-testing:GopeedRemoteTests

xcodebuild test \
  -scheme GopeedRemote \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  -only-testing:GopeedRemoteUITests/SmokeUITests
```

Repeat with an iPad simulator destination when you change adaptive layout.

### Snapshot and connect-screen launch arguments

UI tests and screenshots launch with:

- `-snapshotMode 1` — uses the in-memory mock API client and fixture data
- `-showConnectScreen 1` — with snapshot mode, opens the sign-in screen instead of the fixture session

You can also pass `-gopeedHost` and `-gopeedApiKey`, or the environment keys `GOPEED_LAUNCH_HOST` and `GOPEED_LAUNCH_API_KEY`, to connect on launch.

Keep real server credentials in a gitignored `.env` if you use local verification scripts. Never commit tokens. The repository ignores `.env` and `.env.*`.

## Architecture

| Path | Role |
| --- | --- |
| `App/` | `@main` entry, adaptive `RootView`, `AppSession`, launch environment |
| `Domain/` | OpenAPI models, date parsing, Keychain, server profiles, formatters |
| `Networking/` | `URLSession` Gopeed client, errors, snapshot mock client |
| `Features/` | Connection, Tasks, Add Task, Extensions, Config, Server screens |
| `Resources/` | `Info.plist` and asset catalog |
| `GopeedRemoteTests/` | Unit tests for models, client, profiles, and session |
| `UITests/` | Smoke and screenshot UI tests |
| `project.yml` | XcodeGen source of truth |

`GopeedAPIClientProtocol` covers the Gopeed REST API v1 surface used by the app. See [API coverage](/gopeed-remote-ios/reference/api-coverage/).
