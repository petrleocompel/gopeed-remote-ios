# Security policy

Gopeed Remote **1.x** receives security fixes.

## Reporting a vulnerability

[Report a vulnerability privately on GitHub](https://github.com/petrleocompel/gopeed-remote-ios/security/advisories/new). Keep the details out of public issues and pull requests.

Include the app, OS and Gopeed server versions, steps to reproduce the issue, and the impact you observed. Remove tokens, private hostnames, download links and personal information from screenshots and request samples.

## How the app handles server access

- **Saved credentials.** Gopeed Remote stores each profile’s API token in the iOS Keychain with `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`. The app sends it in the `X-Api-Token` header and never writes it to `UserDefaults` or app logs. Profile metadata, including the server address, lives in `UserDefaults`. Enter the token in the API Key field and keep it out of the URL.
- **Transport.** The connection form warns when you enter an `http://` address. HTTP sends the token in cleartext. Use HTTPS, especially outside a trusted network. You can put a reverse proxy such as [Caddy](https://caddyserver.com/docs/quick-starts/reverse-proxy) or Traefik in front of Gopeed to serve HTTPS.
- **Configuration changes.** Before saving, the Config screen fetches the latest `/api/v1/config` and merges only the fields you edited. This lossless merge preserves the server’s `api` credentials and settings the editor doesn’t expose.
- **Privacy.** The app includes no analytics, tracking or third-party SDKs.
