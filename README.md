# Gopeed Remote

Native iOS & iPadOS remote controller for your self-hosted Gopeed server.

[![iOS 17+](https://img.shields.io/badge/iOS-17%2B-38C07D)](https://developer.apple.com/ios/)
[![iPadOS](https://img.shields.io/badge/iPadOS-17%2B-38C07D)](https://developer.apple.com/ipados/)
[![SwiftUI](https://img.shields.io/badge/SwiftUI-native-4FD68F)](https://developer.apple.com/xcode/swiftui/)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![Docs](https://img.shields.io/badge/docs-GitHub%20Pages-38C07D)](https://petrleocompel.github.io/gopeed-remote-ios/)

<p align="center">
  <img src="docs/public/screenshots/ipad-tasks.png" alt="Gopeed Remote on iPad with sidebar, task list, and inspector" width="720" />
</p>

<p align="center">
  <img src="docs/public/screenshots/iphone-tasks.png" alt="Gopeed Remote iPhone Tasks tab" width="240" />
  <img src="docs/public/screenshots/iphone-connect.png" alt="Gopeed Remote iPhone sign-in screen" width="240" />
</p>

Documentation: [https://petrleocompel.github.io/gopeed-remote-ios/](https://petrleocompel.github.io/gopeed-remote-ios/)

## Key Features

- **iPhone and iPad layouts** — four tabs on iPhone; `NavigationSplitView` with a two-pane task inspector on iPad
- **Remote sign-in** — host URL plus `X-Api-Token`, with tokens stored in the iOS Keychain and multiple saved servers
- **Task control** — live speed and ETA, filters, search, sort, bulk pause/resume/delete, and BitTorrent peer/seeder stats
- **Add tasks** — resolve a URL, pick files, then create; or submit a batch of URLs with partial-success reporting
- **Extensions** — install from Git, enable or disable, edit typed settings, check for updates, and upgrade
- **Lossless server config** — a fresh GET and merge so remote edits do not overwrite server `api` tokens or untouched keys
- **Direct connection** — no analytics SDKs; the app talks only to the Gopeed server you choose

## Connecting to Your Gopeed Server

1. Run Gopeed 1.x or 2.0.0 with the REST API enabled and an API token configured.
2. In the app, enter a host such as `https://gopeed.example.com:9999`.
3. Paste the API token. It is sent as `X-Api-Token` and stored only in the iOS Keychain.
4. Tap **Test Connection**, then **Connect**.

Use HTTPS outside trusted networks. Cleartext `http://` works on a LAN, but the sign-in form warns that the API key would be sent unencrypted. Reverse-proxy examples are in the [connect guide](https://petrleocompel.github.io/gopeed-remote-ios/getting-started/connect/).

## Building from Source

```bash
brew install xcodegen
xcodegen --spec project.yml
open GopeedRemote.xcodeproj
```

Forks should set a development team and, if needed, their own bundle identifier before generating the project:

```bash
export APPLE_TEAM_ID=YOURTEAMID
# Edit PRODUCT_BUNDLE_IDENTIFIER in project.yml, then:
xcodegen --spec project.yml
```

Run unit tests and UI smoke tests on a simulator. Snapshot launches use `-snapshotMode 1`:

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

See the [development guide](https://petrleocompel.github.io/gopeed-remote-ios/guides/development/) for SwiftLint, iPad destinations, and `-showConnectScreen 1`.

## Documentation

Full guides, API coverage, troubleshooting, and the privacy policy:

**[https://petrleocompel.github.io/gopeed-remote-ios/](https://petrleocompel.github.io/gopeed-remote-ios/)**

## Project Layout

```
App/                  # Entry point, adaptive root UI, session
Domain/               # Models, Keychain, server profiles
Networking/           # Gopeed REST client and snapshot mock
Features/             # Connection, Tasks, Add Task, Extensions, Config, Server
Resources/            # Info.plist and assets
GopeedRemoteTests/    # Unit tests
UITests/              # UI smoke and screenshot tests
docs/                 # Astro Starlight documentation site
project.yml           # XcodeGen source of truth
```

## Contributing

Please read [CONTRIBUTING.md](CONTRIBUTING.md). Mobile builds are produced by the maintainer's private CI; community contributions go through GitHub pull requests.

## Security

Report vulnerabilities as described in [SECURITY.md](SECURITY.md).

## License

Source code is available under the [MIT License](LICENSE). The license covers the code only.
