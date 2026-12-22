import Foundation

public extension MockGopeedAPIClient {
    static func defaultServerInfo() -> ServerInfo {
        ServerInfo(version: "2.0.0", runtime: "go1.23.4", os: "linux", arch: "arm64", inDocker: true)
    }

    static func defaultBtStats() -> [String: TaskBtStats] {
        [
            "mock-bt-running": TaskBtStats(
                totalPeers: 84,
                activePeers: 31,
                connectedSeeders: 19,
                seedBytes: 1_342_177_280,
                seedRatio: 0.42,
                seedTime: 3_720
            ),
            "mock-bt-done": TaskBtStats(
                totalPeers: 46,
                activePeers: 12,
                connectedSeeders: 9,
                seedBytes: 4_509_715_660,
                seedRatio: 2.15,
                seedTime: 28_800
            )
        ]
    }

    static func defaultTasks() -> [GopeedTask] {
        let now = Date()
        return [
            makeRunningHTTPTask(now: now),
            makeRunningBTTask(now: now),
            makeWaitingHTTPTask(now: now),
            makePausedHTTPTask(now: now),
            makeDoneArchiveTask(now: now),
            makeDoneSeedingBTTask(now: now),
            makeDoneDocumentTask(now: now),
            makeErrorHTTPTask(now: now)
        ]
    }

    static func defaultConfig() -> DownloaderStoreConfig {
        DownloaderStoreConfig(rawJSON: [
            "downloadDir": .string("/downloads"),
            "maxRunning": .int(5),
            "autoDeleteMissingFileTasks": .bool(false),
            "autoStartTasks": .bool(true),
            "autoCategorize": .bool(true),
            "protocolConfig": defaultProtocolConfigJSON(),
            "proxy": .object(["enable": .bool(false), "system": .bool(true), "scheme": .string("http"), "host": .string("")]),
            "webhook": .object(["enable": .bool(false), "urls": .array([])]),
            "script": .object(["enable": .bool(false), "paths": .array([])]),
            "autoTorrent": .object(["enable": .bool(true), "deleteAfterDownload": .bool(false)]),
            "archive": .object(["autoExtract": .bool(true), "deleteAfterExtract": .bool(false)]),
            "api": .object(["enable": .bool(true), "port": .int(9999)]),
            "categories": defaultCategoriesJSON(),
            "extra": .object(["locale": .string("en_US"), "themeMode": .string("system")])
        ])
    }

    static func defaultExtensions() -> [GopeedExtension] {
        let now = GopeedDateParser.format(Date().addingTimeInterval(-86_400 * 5))
        return [makeYouTubeExtension(timestamp: now), makeGitHubExtension(timestamp: now)]
    }
}

private extension MockGopeedAPIClient {
    static func timestamp(_ minutesAgo: Double, from now: Date) -> String {
        GopeedDateParser.format(now.addingTimeInterval(-minutesAgo * 60))
    }

    static func defaultProtocolConfigJSON() -> JSONValue {
        .object([
            "http": .object(["connections": .int(16), "userAgent": .string("Mozilla/5.0 Gopeed/2.0")]),
            "bt": .object(["listenPort": .int(0), "trackers": .array([])])
        ])
    }

    static func defaultCategoriesJSON() -> JSONValue {
        .array([
            .object(["name": .string("Archives"), "path": .string("/downloads/archives")]),
            .object(["name": .string("ISO Images"), "path": .string("/downloads/iso")])
        ])
    }

    static func makeRunningHTTPTask(now: Date) -> GopeedTask {
        let size: Int64 = 2_791_728_742
        return GopeedTask(
            id: "mock-http-running",
            protocolType: .http,
            name: "ubuntu-24.04.2-desktop-arm64.iso",
            meta: TaskMeta(
                req: DownloadRequest(url: "https://cdimage.ubuntu.com/releases/24.04.2/ubuntu-24.04.2-desktop-arm64.iso"),
                res: ResourceInfo(
                    name: "",
                    size: size,
                    range: true,
                    files: [FileInfo(name: "ubuntu-24.04.2-desktop-arm64.iso", size: size)]
                ),
                opts: DownloadOptions(path: "/downloads/iso", extra: HttpOptsExtra(connections: 16))
            ),
            status: .running,
            uploading: false,
            progress: TaskProgress(used: 96_000_000_000, speed: 18_450_000, downloaded: 1_730_871_820),
            size: size,
            createdAt: timestamp(4, from: now),
            updatedAt: timestamp(0.1, from: now)
        )
    }

    static func makeRunningBTTask(now: Date) -> GopeedTask {
        let files = [
            FileInfo(name: "charge-4k-master.mkv", path: "Blender-4.3-Open-Movie", size: 5_153_960_755),
            FileInfo(name: "project-blend-files.zip", path: "Blender-4.3-Open-Movie", size: 2_684_354_560),
            FileInfo(name: "textures-4k.tar", path: "Blender-4.3-Open-Movie", size: 1_181_116_006)
        ]
        let total = files.reduce(0) { $0 + $1.size }
        return GopeedTask(
            id: "mock-bt-running",
            protocolType: .bt,
            name: "Blender 4.3 Open Movie Assets (4K)",
            meta: TaskMeta(
                req: DownloadRequest(
                    url: "magnet:?xt=urn:btih:0123456789abcdef0123456789abcdef01234567&dn=Blender+4.3+Open+Movie",
                    extra: .bt(BtReqExtra(trackers: ["udp://tracker.opentrackr.org:1337/announce"]))
                ),
                res: ResourceInfo(
                    name: "Blender-4.3-Open-Movie",
                    size: total,
                    range: true,
                    files: files,
                    hash: "0123456789abcdef0123456789abcdef01234567"
                ),
                opts: DownloadOptions(path: "/downloads/media", selectFiles: [0, 1, 2])
            ),
            status: .running,
            uploading: true,
            progress: TaskProgress(
                used: 310_000_000_000,
                speed: 11_240_000,
                downloaded: 3_427_374_102,
                uploadSpeed: 2_860_000,
                uploaded: 1_342_177_280
            ),
            size: nil,
            createdAt: timestamp(18, from: now),
            updatedAt: timestamp(0.1, from: now)
        )
    }

    static func makeWaitingHTTPTask(now: Date) -> GopeedTask {
        let size: Int64 = 817_889_280
        return GopeedTask(
            id: "mock-http-wait",
            protocolType: .http,
            name: "Xcode_16.2_Command_Line_Tools.dmg",
            meta: TaskMeta(
                req: DownloadRequest(url: "https://downloads.example.org/tools/Xcode_16.2_Command_Line_Tools.dmg"),
                res: ResourceInfo(name: "", size: size, range: true, files: [FileInfo(name: "Xcode_16.2_Command_Line_Tools.dmg", size: size)]),
                opts: DownloadOptions(path: "/downloads/dev")
            ),
            status: .wait,
            uploading: false,
            progress: TaskProgress(),
            size: size,
            createdAt: timestamp(2, from: now),
            updatedAt: timestamp(2, from: now)
        )
    }

    static func makePausedHTTPTask(now: Date) -> GopeedTask {
        let size: Int64 = 671_088_640
        return GopeedTask(
            id: "mock-http-paused",
            protocolType: .http,
            name: "debian-12.9.0-arm64-netinst.iso",
            meta: TaskMeta(
                req: DownloadRequest(url: "https://cdimage.debian.org/debian-cd/current/arm64/iso-cd/debian-12.9.0-arm64-netinst.iso"),
                res: ResourceInfo(name: "", size: size, range: true, files: [FileInfo(name: "debian-12.9.0-arm64-netinst.iso", size: size)]),
                opts: DownloadOptions(path: "/downloads/iso")
            ),
            status: .pause,
            uploading: false,
            progress: TaskProgress(used: 38_000_000_000, speed: 0, downloaded: 275_146_342),
            size: size,
            createdAt: timestamp(45, from: now),
            updatedAt: timestamp(20, from: now)
        )
    }

    static func makeDoneArchiveTask(now: Date) -> GopeedTask {
        let size: Int64 = 964_689_920
        return GopeedTask(
            id: "mock-http-done-1",
            protocolType: .http,
            name: "swift-6.0.3-RELEASE-ubuntu24.04-aarch64.tar.gz",
            meta: TaskMeta(
                req: DownloadRequest(url: "https://download.swift.org/swift-6.0.3-release/ubuntu2404-aarch64/swift-6.0.3-RELEASE.tar.gz"),
                res: ResourceInfo(name: "", size: size, range: true, files: [FileInfo(name: "swift-6.0.3-RELEASE-ubuntu24.04-aarch64.tar.gz", size: size)]),
                opts: DownloadOptions(path: "/downloads/dev", extra: HttpOptsExtra(autoExtract: true))
            ),
            status: .done,
            uploading: false,
            progress: TaskProgress(used: 52_000_000_000, speed: 0, downloaded: size, extractStatus: .done, extractProgress: 100),
            size: size,
            createdAt: timestamp(140, from: now),
            updatedAt: timestamp(138, from: now),
            doneAt: timestamp(138, from: now)
        )
    }

    static func makeDoneSeedingBTTask(now: Date) -> GopeedTask {
        let size: Int64 = 2_254_857_830
        return GopeedTask(
            id: "mock-bt-done",
            protocolType: .bt,
            name: "Fedora-Workstation-Live-aarch64-41.iso",
            meta: TaskMeta(
                req: DownloadRequest(url: "magnet:?xt=urn:btih:fedcba9876543210fedcba9876543210fedcba98&dn=Fedora-Workstation-41"),
                res: ResourceInfo(
                    name: "Fedora-Workstation-Live-aarch64-41",
                    size: size,
                    range: true,
                    files: [FileInfo(name: "Fedora-Workstation-Live-aarch64-41.iso", size: size)],
                    hash: "fedcba9876543210fedcba9876543210fedcba98"
                ),
                opts: DownloadOptions(path: "/downloads/iso")
            ),
            status: .done,
            uploading: true,
            progress: TaskProgress(used: 184_000_000_000, speed: 0, downloaded: size, uploadSpeed: 1_150_000, uploaded: 4_509_715_660),
            size: size,
            createdAt: timestamp(520, from: now),
            updatedAt: timestamp(300, from: now),
            doneAt: timestamp(515, from: now)
        )
    }

    static func makeDoneDocumentTask(now: Date) -> GopeedTask {
        let size: Int64 = 44_040_192
        return GopeedTask(
            id: "mock-http-done-2",
            protocolType: .http,
            name: "PostgreSQL-17-Reference-Manual.pdf",
            meta: TaskMeta(
                req: DownloadRequest(url: "https://www.postgresql.org/files/documentation/pdf/17/postgresql-17-A4.pdf"),
                res: ResourceInfo(name: "", size: size, range: true, files: [FileInfo(name: "PostgreSQL-17-Reference-Manual.pdf", size: size)]),
                opts: DownloadOptions(path: "/downloads/docs")
            ),
            status: .done,
            uploading: false,
            progress: TaskProgress(used: 3_400_000_000, speed: 0, downloaded: size),
            size: size,
            createdAt: timestamp(780, from: now),
            updatedAt: timestamp(779, from: now),
            doneAt: timestamp(779, from: now)
        )
    }

    static func makeErrorHTTPTask(now: Date) -> GopeedTask {
        let size: Int64 = 1_610_612_736
        return GopeedTask(
            id: "mock-http-error",
            protocolType: .http,
            name: "Archive-Backup-2026-Q1.zip",
            meta: TaskMeta(
                req: DownloadRequest(url: "https://mirror.example.org/backups/Archive-Backup-2026-Q1.zip"),
                res: ResourceInfo(name: "", size: size, range: true, files: [FileInfo(name: "Archive-Backup-2026-Q1.zip", size: size)]),
                opts: DownloadOptions(path: "/downloads/backups")
            ),
            status: .error,
            uploading: false,
            progress: TaskProgress(used: 19_000_000_000, speed: 0, downloaded: 193_273_528),
            size: size,
            createdAt: timestamp(90, from: now),
            updatedAt: timestamp(88, from: now)
        )
    }

    static func makeYouTubeExtension(timestamp: String) -> GopeedExtension {
        GopeedExtension(
            identity: "gopeed-dev@youtube-downloader",
            name: "youtube-downloader",
            author: "gopeed-dev",
            title: "YouTube Media Extension",
            description: "Resolves adaptive video and audio streams with selectable quality and subtitle tracks.",
            version: "1.4.2",
            homepage: "https://github.com/GopeedLab/gopeed-extension-youtube",
            repository: ExtensionRepository(url: "https://github.com/GopeedLab/gopeed-extension-youtube"),
            scripts: [
                ExtensionScript(
                    event: "onResolve",
                    match: ExtensionMatch(urls: ["*://*.youtube.com/watch*", "*://youtu.be/*"]),
                    entry: "dist/index.js"
                )
            ],
            settings: makeYouTubeSettings(),
            disabled: false,
            devMode: false,
            createdAt: timestamp,
            updatedAt: timestamp
        )
    }

    static func makeYouTubeSettings() -> [ExtensionSetting] {
        [
            ExtensionSetting(
                name: "quality",
                title: "Preferred Quality",
                description: "Target video resolution when multiple streams exist.",
                required: true,
                type: .string,
                value: .string("1080p"),
                options: [
                    ExtensionSettingOption(label: "1080p Full HD", value: .string("1080p")),
                    ExtensionSettingOption(label: "1440p QHD", value: .string("1440p")),
                    ExtensionSettingOption(label: "2160p 4K", value: .string("2160p"))
                ]
            ),
            ExtensionSetting(
                name: "includeSubtitles",
                title: "Download Subtitles",
                description: "Automatically fetch English captions alongside video.",
                required: false,
                type: .boolean,
                value: .bool(true)
            ),
            ExtensionSetting(
                name: "maxFragments",
                title: "Concurrent Fragments",
                description: "Parallel HLS/DASH fragment workers.",
                required: false,
                type: .number,
                value: .int(8)
            )
        ]
    }

    static func makeGitHubExtension(timestamp: String) -> GopeedExtension {
        GopeedExtension(
            identity: "gopeed-dev@github-release-boost",
            name: "github-release-boost",
            author: "gopeed-dev",
            title: "GitHub Release Accelerator",
            description: "Rewrites GitHub release asset URLs through a configurable mirror and matches platform builds.",
            version: "2.1.0",
            homepage: "https://github.com/GopeedLab/gopeed-extension-github",
            repository: ExtensionRepository(url: "https://github.com/GopeedLab/gopeed-extension-github"),
            scripts: [
                ExtensionScript(
                    event: "onResolve",
                    match: ExtensionMatch(urls: ["*://github.com/*/releases/download/*"]),
                    entry: "index.js"
                )
            ],
            settings: [
                ExtensionSetting(
                    name: "mirrorPrefix",
                    title: "Mirror Base URL",
                    description: "Optional reverse-proxy prefix for release downloads.",
                    required: false,
                    type: .string,
                    value: .string("")
                ),
                ExtensionSetting(
                    name: "preferArm64",
                    title: "Prefer ARM64 Assets",
                    description: "Automatically select arm64/aarch64 artifacts in multi-file releases.",
                    required: false,
                    type: .boolean,
                    value: .bool(true)
                )
            ],
            disabled: true,
            devMode: false,
            createdAt: timestamp,
            updatedAt: timestamp
        )
    }
}
