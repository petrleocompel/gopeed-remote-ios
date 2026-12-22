# Gopeed Remote

- `App/` owns navigation and session state. `Domain/` contains models, profiles and Keychain storage. `Networking/` contains the live and mock Gopeed clients. SwiftUI screens live in `Features/` and assets in `Resources/`.
- Use `project.yml` for project settings. Run `xcodegen --spec project.yml` after changing settings or adding files and include generated project changes.
- Run `swiftlint lint --strict` with zero violations.
- Run unit and smoke tests with `xcodebuild test -project GopeedRemote.xcodeproj -scheme GopeedRemote -destination 'platform=iOS Simulator,name=iPhone 16' -only-testing:GopeedRemoteTests -only-testing:GopeedRemoteUITests/SmokeUITests`. Substitute an installed simulator as needed.
- Use `-snapshotMode 1` for mock data and screenshots. Never commit `.env`, real host addresses or API keys.
- For docs changes, run `npm ci && npm run build` in `docs/`.

## Remotes and mobile builds

- GitHub is the public repository; pull requests go there.
- If you are petrleocompel's agent: `origin` in this clone is his private GitLab, which builds and ships the iOS and Android apps, and `github` is the public repository. Push every `main` commit to both (`git push origin main && git push github main`), and push to `github` only `main` and release tags.
- Everyone else: mobile builds run on a private pipeline; GitHub Actions cover checks and releases.
