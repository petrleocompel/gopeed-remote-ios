# Contributing to Gopeed Remote

All community contributions go through GitHub pull requests against `main`. For vulnerabilities, follow the [private reporting instructions](SECURITY.md).

## Run the app

Use macOS with Xcode 16 or later, the iOS 17.0 or newer SDK and an iPhone or iPad simulator running version 17 or later. Install XcodeGen and SwiftLint, then generate the project from the repository root.

```sh
brew install xcodegen
brew install swiftlint
xcodegen --spec project.yml
open GopeedRemote.xcodeproj
```

If `xcode-select -p` points to the standalone Command Line Tools, run `export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` in your shell before using SwiftLint or `xcodebuild`. Adjust the path if you installed Xcode elsewhere.

Select the **GopeedRemote** scheme and a simulator. To explore the app without a Gopeed server, add `-snapshotMode 1` under **Edit Scheme → Run → Arguments Passed On Launch**. This uses the mock API and sample tasks. Add `-showConnectScreen 1` to start at the connection form.

For a physical device, sign in to Xcode with your Apple account. In the local Debug build settings, set `APPLE_TEAM_ID` to your team ID (`DEVELOPMENT_TEAM` references it) and set the app target’s `PRODUCT_BUNDLE_IDENTIFIER` to a unique ID you control. Keep signing overrides out of commits. Regenerating the project resets edits made in Xcode.

## Check your changes

Run SwiftLint from the repository root. The target is zero violations.

```sh
swiftlint lint --strict
```

Choose an installed simulator from `xcrun simctl list devices available`. Replace the example name below if needed. This runs the unit tests and the UI smoke tests together.

```sh
xcodebuild test -project GopeedRemote.xcodeproj -scheme GopeedRemote \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  -only-testing:GopeedRemoteTests \
  -only-testing:GopeedRemoteUITests/SmokeUITests
```

`SmokeUITests` passes `-snapshotMode 1` automatically. Neither suite needs live credentials.

For changes in `docs/`, use Node.js 22 or later. GitHub Actions uses Node.js 24.

```sh
cd docs
npm ci
npm run build
```

## Open a pull request

Describe the problem, what changed and how you tested it. For UI changes, include screenshots using sample data. Keep real server addresses, API keys and `.env` out of commits and screenshots.

If you change project settings or add source files, update `project.yml` as needed, regenerate the project and include the corresponding `GopeedRemote.xcodeproj` changes. GitHub Actions checks repository files and builds the docs. The maintainer’s private CI handles mobile release builds.
