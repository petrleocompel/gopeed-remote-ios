---
title: Connect to Gopeed
description: Sign in to a self-hosted Gopeed server from iPhone or iPad.
---

Gopeed Remote talks directly to your Gopeed REST API. You need a reachable server, then a host URL and API token in the app.

## Prerequisites

- A Gopeed **1.x** or **2.0.0** server with the REST API enabled.
- An API token configured on that server. The app sends it as the `X-Api-Token` header.
- Network reachability from the iPhone or iPad to the host, including Local Network permission when the server is on your LAN.
- Prefer HTTPS for anything outside a trusted network. The sign-in form warns when the host uses cleartext `http://`.

The default Gopeed listen port is `9999`. Example hosts used in this documentation:

- `https://gopeed.example.com:9999`
- `http://gopeed.home.arpa:9999`
- `https://gopeed.example.com`

Host URLs must start with `http://` or `https://`. Trailing slashes are stripped. A reverse-proxy subpath such as `https://gopeed.example.com/remote` is preserved.

## First sign-in

1. Open Gopeed Remote. If no session is restored, the connection screen appears.
2. Enter **Host URL**, for example `https://gopeed.example.com:9999`. Use **Paste** if the URL is on the clipboard.
3. Enter **API Key**. The field is optional in the UI because a server can run without a token, but authenticated servers require it. The token is sent as `X-Api-Token` and stored in the iOS Keychain.
4. Optionally set **Server Name** for the saved profile list.
5. Tap **Test Connection**. A successful check shows the Gopeed version and platform, for example `Gopeed v2.0.0 · linux/arm64`.
6. Tap **Connect**. The app loads tasks and starts live polling.

<figure>
  <img
    src="/gopeed-remote-ios/screenshots/iphone-connect.png"
    alt="iPhone connection screen with Host URL, API Key, Test Connection, and Saved Servers"
  />
  <figcaption>Connection screen on iPhone</figcaption>
</figure>

<figure>
  <img
    src="/gopeed-remote-ios/screenshots/ipad-connect.png"
    alt="iPad connection screen with Host URL, API Key, and a saved Home NAS Gopeed profile"
  />
  <figcaption>Connection screen on iPad</figcaption>
</figure>

### Saved Servers

Successful connections are stored as profiles. Profile names and host URLs live on device; API tokens stay in the Keychain.

- Tap a saved server to reconnect.
- Use the pencil button to edit the host, name, or token.
- Delete a profile to remove it from this device. The Gopeed server itself is unchanged.
- If you change a saved host to a different origin, the prefilled API key is cleared so the old token is not sent to a new server.

On the **Server** tab or **Server & Connection** sidebar item you can switch profiles, add or manage servers, and **Disconnect**. Disconnect returns you to the connection screen and keeps saved profiles.

## Reverse proxy and HTTPS

Expose Gopeed over HTTPS so the API token is not sent in cleartext. Point the proxy at the Gopeed process, then use the public HTTPS URL in the app.

### Caddy

```txt
gopeed.example.com {
	reverse_proxy gopeed.home.arpa:9999
}
```

Then connect with `https://gopeed.example.com`.

### Traefik

```yaml
http:
  routers:
    gopeed:
      rule: Host(`gopeed.example.com`)
      entryPoints:
        - websecure
      service: gopeed
      tls:
        certResolver: letsencrypt
  services:
    gopeed:
      loadBalancer:
        servers:
          - url: http://gopeed.home.arpa:9999
```

If the proxy mounts Gopeed under a path, include that path in the host URL, for example `https://gopeed.example.com/gopeed`.

## Next steps

- [Feature guide](/gopeed-remote-ios/guides/features/) for tasks, extensions, and server config
- [Troubleshooting](/gopeed-remote-ios/reference/troubleshooting/) for 401 errors, Local Network permission, and HTTP vs HTTPS
