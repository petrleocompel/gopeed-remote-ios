---
title: Troubleshooting
description: Common Gopeed Remote connection, permission, and build issues.
---

## HTTP 401 unauthorized

The app reports `Authentication failed. Check your server API token.` when the server returns HTTP 401 or API code `1001`.

- Confirm the token matches the Gopeed server configuration.
- The token is sent as `X-Api-Token`. A missing or mistyped token fails authenticated servers.
- After editing a saved profile, use **Test Connection** before **Connect**.
- If you changed the host origin, re-enter the API key. The form clears a prefilled key when the origin changes.

## iOS Local Network permission

On first contact with a LAN host, iOS asks for Local Network access. The usage string is: “Gopeed Remote connects to your Gopeed download manager server on your local network.”

If you denied the prompt, open **Settings → Privacy & Security → Local Network** and enable Gopeed Remote. Then retry **Test Connection**.

## Cleartext HTTP vs HTTPS

`http://` hosts work, including on a trusted LAN, because the app allows arbitrary loads. The connection form still warns: “HTTP sends your API key in cleartext. Use HTTPS outside trusted networks.”

Put Gopeed behind HTTPS with a reverse proxy. Examples are in [Connect to Gopeed](/gopeed-remote-ios/getting-started/connect/). Then use a URL such as `https://gopeed.example.com`.

ATS and certificate failures show up as network errors. For a private CA, install trust on the device or terminate TLS at a proxy with a publicly trusted certificate.

## XcodeGen regeneration

The Xcode project is generated from `project.yml`. After editing that file, or after a clone that is missing generated settings:

```bash
brew install xcodegen
xcodegen --spec project.yml
open GopeedRemote.xcodeproj
```

If schemes or targets look stale, regenerate and reopen the project.

## Signing override for forks

The generated project takes the development team from `APPLE_TEAM_ID`:

```bash
export APPLE_TEAM_ID=YOURTEAMID
xcodegen --spec project.yml
```

Forks should also set their own `PRODUCT_BUNDLE_IDENTIFIER` values in `project.yml` before regenerating. Automatic signing then uses the team from the environment.

## Connection test succeeds, then the task list is empty

After connect, if there are no active tasks but the server has other tasks, the app switches the filter to **All**. Pull to refresh, or check **All** / **Completed** if you expected finished downloads.
