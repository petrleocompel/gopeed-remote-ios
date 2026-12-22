---
title: Features
description: Tasks, add-task flows, extensions, server config, and live polling in Gopeed Remote.
---

After you connect, Gopeed Remote keeps a live view of the server. On iPhone the shell is four tabs: **Tasks**, **Extensions**, **Config**, and **Server**. On iPad a sidebar lists task filters plus Extensions, Server Config, and Server & Connection. When the detail column is wide enough, Tasks uses a two-pane list and inspector.

<figure>
  <img
    src="/gopeed-remote-ios/screenshots/ipad-tasks.png"
    alt="iPad layout with task filters in the sidebar, the active task list, and a task inspector"
  />
  <figcaption>iPad Tasks layout with sidebar, list, and inspector</figcaption>
</figure>

## Tasks

The task list shows combined download and upload speed, active and total counts, and per-task progress.

### Filters, search, and sort

Filters:

- **Active** — ready, running, and waiting
- **All**
- **Paused**
- **Completed**
- **Errors**

On iPhone, filters appear as chips with counts. On iPad they live in the sidebar.

Search matches the display name, request URL, and raw URL. Sort options are Newest First, Oldest First, Name (A–Z), Largest First, Fastest First, and Progress.

Pull to refresh, or let the Server screen polling interval refresh the list while the app is active.

### Pause, resume, and delete

Each row can pause or resume, and swipe or context menus expose the same actions. The status strip menu offers **Pause All**, **Resume All**, and **Clear Completed**.

**Select** enables bulk pause, resume, and delete.

Delete always asks whether to:

- **Remove Task Only** — delete the task record
- **Delete Task & Files** — delete the task and downloaded files on the server (`force=true`)

The same choice applies to bulk delete and Clear Completed.

### Task detail

The inspector shows downloaded size, download and upload speed, ETA, elapsed time, uploaded bytes, files, and request metadata. URLs can be copied. Error tasks offer **Retry**.

**Edit** opens a patch sheet:

- HTTP tasks: change the URL and add custom headers. Headers already stored on the server stay in place; Gopeed merges omitted headers on update.
- BitTorrent tasks: change which files are selected.

### BitTorrent live stats

BitTorrent tasks load `/api/v1/tasks/{id}/stats` and show active/total peers, connected seeders, seed bytes, seed ratio, and seed time. While a torrent is running or uploading, stats refresh on the same cadence as task polling.

## Add Task

Tap **+** to open **Add Task**.

### Single

1. Enter an HTTP URL or magnet link.
2. Optionally tap **Resolve Resource**. The app calls `POST /api/v1/resolve`, then shows name, size, range support, and a file picker.
3. Set download options: custom name, save path, connections, skip TLS verification, auto-extract (with optional archive password and delete-after-extract), auto-convert torrent files, and custom HTTP headers.
4. Tap **Create Task**. If the current resolve result is still valid, the app creates the task from the resolve ID and selected files. Otherwise it creates the task from the request.

Changing the URL, headers, or TLS option invalidates the previous resolve result.

### Batch

**Batch** accepts one URL or magnet link per line, plus a shared save path and connection count. The app posts `POST /api/v1/tasks/batch`. If the server creates fewer tasks than submitted URLs, the sheet reports partial success, for example `Created 2 of 3 tasks.`

## Extensions

The Extensions list shows installed extensions, version badges, author, and an enable toggle.

- **Install Extension** accepts a Git repository URL, or a local folder path on the Gopeed server when **Developer Mode** is on.
- Open an extension to toggle it, copy identity and links, check for updates, upgrade, edit settings, or uninstall.
- Settings are generated from the extension manifest: booleans, numbers, strings, option pickers, and secure fields for sensitive names.

## Server Config

**Config** edits the remote downloader settings:

- Download directory, max concurrent downloads, default HTTP connections
- Auto-start, auto-categorize, auto-delete missing file tasks
- Archive auto-extract and delete-after-extract
- Auto-torrent and delete `.torrent` after download
- Proxy enable, system proxy, scheme, host, username, and password
- Webhooks and script paths

Saving does not PUT the in-memory draft alone. The app GETs a fresh config, merges only keys that changed since the editor loaded, then PUTs the result. Untouched keys such as `api`, `categories`, and nested custom fields stay as the server currently has them. See [API coverage](/gopeed-remote-ios/reference/api-coverage/) for the merge behavior.

**Revert** restores the loaded baseline. **Save** is enabled only when the draft differs from that baseline.

## Server Info and polling

The **Server** screen shows the connected profile, host URL, Gopeed version, runtime, OS/architecture, Docker flag, and live task metrics.

**Refresh Cadence** controls how often the app polls tasks while it is in the foreground:

| Setting | Interval |
| --- | --- |
| 1 second | Fast |
| 2 seconds | Default |
| 5 seconds | Relaxed |
| 10 seconds | Slow |
| Manual only | No automatic polling |

Polling pauses when the app leaves the foreground. Saved servers can be switched here, and **Disconnect** returns to the connection screen.
