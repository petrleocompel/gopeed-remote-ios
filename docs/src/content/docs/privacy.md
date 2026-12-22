---
title: Privacy Policy
description: Gopeed Remote collects no personal data and talks only to the Gopeed server you choose.
---

**Last updated:** 22 December 2026

This privacy policy describes how the Gopeed Remote iOS and iPadOS app handles information.

## Summary

Gopeed Remote collects **zero personal data**. It includes **no analytics, advertising, or crash-reporting SDKs**. The app communicates **directly** with the Gopeed server URL you enter. There is no intermediary service operated by the app developer.

## Information stored on your device

To reconnect to servers you choose, the app stores:

- Server profile names and host URLs on device
- API tokens in the **local iOS Keychain**, with accessibility after first unlock, this device only
- Your preferred task polling interval

API tokens are not written to UserDefaults. Snapshot and UI-test launches use an in-memory store instead of the Keychain.

## Information sent to your Gopeed server

When you connect, the app sends the host URL you entered and, if provided, the API token in the `X-Api-Token` header. Subsequent requests stay between the device and that server: task lists, create/pause/resume/delete, extensions, and configuration.

The developer does not receive those requests, tokens, download URLs, or file names.

## Network permission

iOS may ask for Local Network access so the app can reach a Gopeed server on your LAN. That permission is used only to connect to the host you specify.

## Children

The app is a utility for managing a download server you operate. It does not knowingly collect personal information from anyone, including children.

## Changes

If this policy changes, the updated text will be published at this URL.

## Contact

For privacy questions or support, open an issue on [GitHub Issues](https://github.com/petrleocompel/gopeed-remote-ios/issues).
