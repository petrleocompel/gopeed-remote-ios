# Gopeed Remote

Native iOS & iPadOS remote controller for self-hosted [Gopeed](https://gopeed.com) download manager instances.

Peelco iOS app — XcodeGen + Fastlane.

## Features

- **Remote Server Sign-In**: Connect to any Gopeed REST API host with `X-Api-Token` authentication stored securely in the iOS Keychain, with multi-server profile switching.
- **Adaptive iPhone & iPad UI**: Split-view sidebar + task list + inspector layout on iPad; streamlined tab bar with filter chips on iPhone.
- **Full Task Control**: Live speed & progress monitoring, search/sort/filter across hundreds of tasks, pause/resume/edit/delete (single & batch), resolve-before-create with file selection, batch URL submission, and BitTorrent peer/seeder stats.
- **Extensions Manager**: Install from Git URL, enable/disable, check/apply updates, configure dynamic extension settings, and delete extensions.
- **Server Configuration**: Manage download directory, concurrency limits, proxy, auto-torrent, archive auto-extract, webhooks, scripts, and protocol defaults without overwriting untouched server keys.

## Requirements

- Xcode (iOS 17.0+)
- [XcodeGen](https://github.com/yonaskolb/XcodeGen): `brew install xcodegen`
- Ruby + Bundler
- Optional screenshots: ImageMagick (`brew install imagemagick`)

## Setup

```bash
xcodegen --spec project.yml
open GopeedRemote.xcodeproj
bundle install
```

### Local testing with `.env`

Create a gitignored `.env` file in the repository root for local verification scripts (never committed):

```bash
GOPEED_HOST=http://your-gopeed-host:9999
GOPEED_API_KEY=your-api-token
```

## Identity

| Field | Value |
|-------|-------|
| Bundle ID | `cz.peelco.gopeed-remote` |
| Team | `YOUR_TEAM_ID` |
| Scheme | `GopeedRemote` |

## Fastlane

```bash
bundle exec fastlane generate_project
bundle exec fastlane dev              # lint + test + debug IPA
bundle exec fastlane beta             # Release IPA → TestFlight
bundle exec fastlane internal         # ad-hoc IPA
bundle exec fastlane screenshots      # capture + flatten
bundle exec fastlane store_assets     # screenshots + metadata upload
```

Set `FASTLANE_RUN_XCODEGEN=1` to regenerate the project before build/screenshot lanes.

### App Store Connect API key

Prefer CI / env (never commit `.p8` or keys):

- `APP_STORE_CONNECT_KEY_ID`
- `APP_STORE_CONNECT_ISSUER_ID`
- `APP_STORE_CONNECT_KEY_PATH` **or** `APP_STORE_CONNECT_KEY` (base64 PEM)

Local fallback: `fastlane/AuthKey_<KEY_ID>.p8` (gitignored) plus the key/issuer env vars.

Also: `APPLE_TEAM_ID`, `APP_IDENTIFIER`, optional `CHANGELOG`, `FASTLANE_APPLE_ID`.

## GitLab CI

macOS runners (`tags: [macos]`). Pipeline:

1. **validate** — `fastlane dev` on MRs and branches
2. **distribute** — on `main`: internal + TestFlight

CI sets `VERSION_CODE=$CI_PIPELINE_IID` for build numbers.

Configure protected CI variables for the ASC API key trio and team ID.

## URLs (App Store metadata)

- Marketing: https://petrleocompel.github.io/gopeed-remote-ios/
- Privacy: https://petrleocompel.github.io/gopeed-remote-ios/privacy/
- Support: https://github.com/petrleocompel/gopeed-remote-ios/issues

## Project layout

```
App/                  # @main, root adaptive UI, AppEnvironment
Domain/               # Gopeed OpenAPI models, Keychain, profiles, formatters
Networking/           # URLSession REST client + Snapshot mock client
Features/             # Connection, Tasks, AddTask, Extensions, Config, Server
Resources/            # Info.plist, Assets.xcassets
GopeedRemoteTests/    # Unit tests
UITests/              # UI & App Store screenshot tests
project.yml           # XcodeGen source of truth
fastlane/             # lanes, Snapfile, metadata
```

Regenerate after editing `project.yml`:

```bash
xcodegen --spec project.yml
```
