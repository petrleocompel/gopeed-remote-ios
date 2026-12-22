---
title: API Coverage
description: Gopeed OpenAPI v1 endpoints implemented by Gopeed Remote, plus Gopeed 2.0.0 compatibility notes.
---

`URLSessionGopeedAPIClient` implements every operation on `GopeedAPIClientProtocol`: **16 Gopeed OpenAPI v1 endpoints** and **24 operations**. Authenticated requests send `X-Api-Token` when a token is present.

## Endpoints

| Endpoint | Method | Client operation | Purpose |
| --- | --- | --- | --- |
| `/api/v1/info` | `GET` | `getServerInfo` | Server version, runtime, OS, architecture |
| `/api/v1/resolve` | `POST` | `resolve` | Resolve a URL or magnet before create |
| `/api/v1/tasks` | `POST` | `createTask` | Create from a resolve ID or a download request |
| `/api/v1/tasks/batch` | `POST` | `createTaskBatch` | Create several tasks in one request |
| `/api/v1/tasks` | `GET` | `getTasks` | List tasks, optionally filtered by id/status |
| `/api/v1/tasks/{id}` | `GET` | `getTask` | Fetch one task |
| `/api/v1/tasks/{id}` | `PATCH` | `patchTask` | Update request or options |
| `/api/v1/tasks/{id}` | `DELETE` | `deleteTask` | Delete one task; `force=true` also deletes files |
| `/api/v1/tasks` | `DELETE` | `deleteTasks` | Delete tasks by ids or status filters |
| `/api/v1/tasks/{id}/pause` | `PUT` | `pauseTask` | Pause one task |
| `/api/v1/tasks/pause` | `PUT` | `pauseTasks` | Pause tasks by ids or status filters |
| `/api/v1/tasks/{id}/continue` | `PUT` | `continueTask` | Resume one task |
| `/api/v1/tasks/continue` | `PUT` | `continueTasks` | Resume tasks by ids or status filters |
| `/api/v1/tasks/{id}/stats` | `GET` | `getTaskStats` | BitTorrent peer and seed stats |
| `/api/v1/config` | `GET` | `getConfig` | Read downloader configuration |
| `/api/v1/config` | `PUT` | `putConfig` | Write downloader configuration |
| `/api/v1/extensions` | `GET` | `getExtensions` | List installed extensions |
| `/api/v1/extensions/{identity}` | `GET` | `getExtension` | Fetch one extension |
| `/api/v1/extensions` | `POST` | `installExtension` | Install from Git URL or dev path |
| `/api/v1/extensions/{identity}` | `DELETE` | `deleteExtension` | Uninstall an extension |
| `/api/v1/extensions/{identity}/settings` | `PUT` | `updateExtensionSettings` | Save extension settings |
| `/api/v1/extensions/{identity}/switch` | `PUT` | `switchExtension` | Enable or disable an extension |
| `/api/v1/extensions/{identity}/update` | `GET` | `checkExtensionUpdate` | Check for a newer version |
| `/api/v1/extensions/{identity}/update` | `POST` | `updateExtension` | Apply an available upgrade |

List filters use repeated `id`, `status`, and `notStatus` query items. Array payloads treat `"data": null` as an empty list.

HTTP 401 and server code `1001` both surface as an authentication failure.

## Gopeed 2.0.0 compatibility

Live Gopeed 2.0.0 servers differ from a strict reading of older payloads. The client and models account for:

- **Nanosecond timestamps.** `createdAt`, `updatedAt`, and `doneAt` may include up to 9 fractional digits. The parser truncates to milliseconds before `ISO8601DateFormatter`.
- **Optional top-level `size`.** Task size may be omitted. Display size falls back to `meta.res.size`, then `meta.opts.size`.
- **`msg` vs `message`.** Error envelopes may use either field. The app prefers a non-empty `message`, then `msg`.
- **Batch `{taskIds, parentId}`.** Batch create accepts the object form and a legacy bare array of IDs.
- **Nested BT `snapshot` / `runtime` stats.** Stats may be top-level or nested. Runtime values win, then snapshot, then top-level fields.
- **Lossless config merge.** Config is stored as raw JSON. On save, the app GETs a fresh document and merges only keys that changed in the editor, including nested objects. Server `api` tokens and untouched keys survive.

Elapsed time uses `progress.used` as nanoseconds. Numeric fields decode from integers or finite floating-point values.
