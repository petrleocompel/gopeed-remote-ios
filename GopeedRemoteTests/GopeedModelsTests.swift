import Foundation
@testable import GopeedRemote
import XCTest

final class GopeedModelsTests: XCTestCase {
    func testDecodeServerInfoPayloadWithEmptyMsg() throws {
        let json = """
        {
          "code": 0,
          "msg": "",
          "data": {
            "version": "2.0.0",
            "runtime": "go1.23.4",
            "os": "linux",
            "arch": "arm64",
            "inDocker": true
          }
        }
        """
        let envelope = try JSONDecoder().decode(APIResponse<ServerInfo>.self, from: Data(json.utf8))

        XCTAssertTrue(envelope.isSuccess)
        XCTAssertEqual(envelope.code, 0)
        XCTAssertEqual(envelope.msg, "")
        XCTAssertNil(envelope.message)

        let info = try XCTUnwrap(envelope.data)
        XCTAssertEqual(info.version, "2.0.0")
        XCTAssertEqual(info.runtime, "go1.23.4")
        XCTAssertEqual(info.os, "linux")
        XCTAssertEqual(info.arch, "arm64")
        XCTAssertEqual(info.inDocker, true)

        XCTAssertEqual(APIResponse<EmptyData>(code: 1000, msg: "fallback", message: "primary").errorMessage, "primary")
        XCTAssertEqual(APIResponse<EmptyData>(code: 1000, msg: "from msg", message: "   ").errorMessage, "from msg")
        XCTAssertEqual(APIResponse<EmptyData>(code: 1005, msg: "", message: nil).errorMessage, "Server returned error code 1005.")
    }

    func testDecodeTasksPayloadWithNullMessageResFallbackAndFractionalTimestamps() throws {
        let json = """
        {
          "code": 0,
          "message": null,
          "data": [
            {
              "id": "task-res-fallback",
              "protocol": "http",
              "name": "sample-video.mp4",
              "meta": {
                "req": {
                  "url": "https://cdn.gopeed.test/files/sample-video.mp4",
                  "rawUrl": "https://share.gopeed.test/v/abc123"
                },
                "res": {
                  "name": "sample-video.mp4",
                  "size": 1048576,
                  "range": true,
                  "files": [{ "name": "sample-video.mp4", "path": "", "size": 1048576 }]
                },
                "opts": { "path": "/downloads/video" }
              },
              "status": "running",
              "uploading": false,
              "progress": { "used": 12500000000, "speed": 65536, "downloaded": 524288 },
              "createdAt": "2026-11-11T16:49:24.811214167Z",
              "updatedAt": "2023-03-04T19:11:01.8468886+08:00",
              "doneAt": null,
              "needsPreparation": true
            }
          ]
        }
        """
        let envelope = try JSONDecoder().decode(APIResponse<[GopeedTask]>.self, from: Data(json.utf8))
        XCTAssertTrue(envelope.isSuccess)
        XCTAssertNil(envelope.message)

        let task = try XCTUnwrap(envelope.data?.first)
        XCTAssertNil(task.size)
        XCTAssertEqual(task.totalSize, 1_048_576)
        XCTAssertNil(task.doneAt)
        XCTAssertNil(task.doneDate)
        XCTAssertEqual(task.needsPreparation, true)
        XCTAssertEqual(task.meta.req.rawUrl, "https://share.gopeed.test/v/abc123")

        assertUTC(try XCTUnwrap(task.createdDate), year: 2026, month: 11, day: 11, hour: 16, minute: 49, second: 24)
        assertUTC(try XCTUnwrap(task.updatedDate), year: 2023, month: 3, day: 4, hour: 11, minute: 11, second: 1)
    }

    func testDecodeTasksPayloadWithOptsSizeFallbackAndPlainTimestamp() throws {
        let json = """
        {
          "code": 0,
          "message": null,
          "data": [
            {
              "id": "task-opts-fallback",
              "protocol": "http",
              "name": "archive.tar.gz",
              "meta": {
                "req": { "url": "https://cdn.gopeed.test/files/archive.tar.gz" },
                "opts": { "path": "/downloads/archives", "size": 524288 }
              },
              "status": "done",
              "uploading": false,
              "progress": { "used": 4000000000, "speed": 0, "downloaded": 524288 },
              "createdAt": "2016-01-17T09:52:54Z",
              "updatedAt": "2016-01-17T09:52:54Z",
              "doneAt": "2016-01-17T09:53:10Z"
            }
          ]
        }
        """
        let envelope = try JSONDecoder().decode(APIResponse<[GopeedTask]>.self, from: Data(json.utf8))
        let task = try XCTUnwrap(envelope.data?.first)

        XCTAssertNil(task.size)
        XCTAssertNil(task.meta.res)
        XCTAssertEqual(task.totalSize, 524_288)
        XCTAssertNotNil(task.doneDate)
        assertUTC(try XCTUnwrap(task.createdDate), year: 2016, month: 1, day: 17, hour: 9, minute: 52, second: 54)
    }

    func testTaskProgressETAElapsedSecondsAndFractionClamping() {
        let running = makeTask(status: .running, size: 1_000_000, downloaded: 250_000, speed: 50_000, usedNs: 12_500_000_000)
        XCTAssertEqual(running.elapsedSeconds, 12.5, accuracy: 0.0001)
        XCTAssertEqual(running.fractionCompleted, 0.25, accuracy: 0.0001)
        XCTAssertEqual(running.estimatedTimeRemaining ?? -1, 15.0, accuracy: 0.0001)

        let donePartial = makeTask(status: .done, size: 1_000_000, downloaded: 400_000, speed: 0, usedNs: 5_000_000_000)
        XCTAssertEqual(donePartial.fractionCompleted, 1.0, accuracy: 0.0001)
        XCTAssertNil(donePartial.estimatedTimeRemaining)

        let zeroSize = makeTask(status: .running, size: 0, downloaded: 50_000, speed: 10_000, usedNs: 1_000_000_000)
        XCTAssertEqual(zeroSize.fractionCompleted, 0.0, accuracy: 0.0001)
        XCTAssertNil(zeroSize.estimatedTimeRemaining)

        let overflow = makeTask(status: .running, size: 500, downloaded: 900, speed: 100, usedNs: 2_000_000_000)
        XCTAssertEqual(overflow.fractionCompleted, 1.0, accuracy: 0.0001)
        XCTAssertNil(overflow.estimatedTimeRemaining)

        let negative = makeTask(status: .running, size: 1_000, downloaded: -50, speed: 0, usedNs: 0)
        XCTAssertEqual(negative.fractionCompleted, 0.0, accuracy: 0.0001)

        let paused = makeTask(status: .pause, size: 1_000_000, downloaded: 500_000, speed: 10_000, usedNs: 3_000_000_000)
        XCTAssertNil(paused.estimatedTimeRemaining)
    }

    func testLosslessDownloaderStoreConfigRoundTrip() throws {
        let rawConfigJSON = """
        {
          "api": { "token": "keep-secret" },
          "categories": [{ "nameKey": "categoryVideo" }],
          "downloadDir": "/downloads",
          "maxRunning": 5,
          "extra": { "themeMode": "dark" }
        }
        """
        var config = try JSONDecoder().decode(DownloaderStoreConfig.self, from: Data(rawConfigJSON.utf8))
        XCTAssertEqual(config.downloadDir, "/downloads")
        XCTAssertEqual(config.maxRunning, 5)

        config.downloadDir = "/mnt/nas/downloads"
        config.maxRunning = 12

        let reencodedData = try JSONEncoder().encode(config)
        let roundTripped = try JSONDecoder().decode([String: JSONValue].self, from: reencodedData)

        XCTAssertEqual(roundTripped["downloadDir"], .string("/mnt/nas/downloads"))
        XCTAssertEqual(roundTripped["maxRunning"], .int(12))
        XCTAssertEqual(roundTripped["api"], .object(["token": .string("keep-secret")]))
        XCTAssertEqual(roundTripped["categories"], .array([.object(["nameKey": .string("categoryVideo")])]))
        XCTAssertEqual(roundTripped["extra"], .object(["themeMode": .string("dark")]))
    }

    // MARK: - Helpers

    private func makeTask(
        status: TaskStatus,
        size: Int64,
        downloaded: Int64,
        speed: Int64,
        usedNs: Int64
    ) -> GopeedTask {
        GopeedTask(
            id: "task-progress-test",
            protocolType: .http,
            name: "fixture.bin",
            meta: TaskMeta(req: DownloadRequest(url: "http://gopeed.test/fixture.bin")),
            status: status,
            progress: TaskProgress(used: usedNs, speed: speed, downloaded: downloaded),
            size: size,
            createdAt: "2026-01-01T00:00:00Z",
            updatedAt: "2026-01-01T00:01:00Z"
        )
    }

    // swiftlint:disable:next function_parameter_count
    private func assertUTC(
        _ date: Date,
        year: Int,
        month: Int,
        day: Int,
        hour: Int,
        minute: Int,
        second: Int,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        XCTAssertEqual(parts.year, year, file: file, line: line)
        XCTAssertEqual(parts.month, month, file: file, line: line)
        XCTAssertEqual(parts.day, day, file: file, line: line)
        XCTAssertEqual(parts.hour, hour, file: file, line: line)
        XCTAssertEqual(parts.minute, minute, file: file, line: line)
        XCTAssertEqual(parts.second, second, file: file, line: line)
    }
}

extension GopeedModelsTests {
    func testTaskBtStatsDecodesNestedRuntimeAndSnapshotWithOptionalFields() throws {
        let nestedJSON = """
        {
          "snapshot": {
            "totalPeers": 90,
            "activePeers": 10,
            "connectedSeeders": 14,
            "seedBytes": 8192
          },
          "runtime": {
            "activePeers": 22,
            "seedRatio": 1.75
          }
        }
        """
        let stats = try JSONDecoder().decode(TaskBtStats.self, from: Data(nestedJSON.utf8))
        XCTAssertEqual(stats.totalPeers, 90)
        XCTAssertEqual(stats.activePeers, 22)
        XCTAssertEqual(stats.connectedSeeders, 14)
        XCTAssertEqual(stats.seedBytes, 8192)
        XCTAssertEqual(try XCTUnwrap(stats.seedRatio), 1.75, accuracy: 0.0001)
        XCTAssertNil(stats.seedTime)

        let emptyStats = try JSONDecoder().decode(TaskBtStats.self, from: Data("{}".utf8))
        XCTAssertNil(emptyStats.totalPeers)
        XCTAssertNil(emptyStats.activePeers)
        XCTAssertNil(emptyStats.connectedSeeders)
        XCTAssertNil(emptyStats.seedBytes)
        XCTAssertNil(emptyStats.seedRatio)
        XCTAssertNil(emptyStats.seedTime)
    }

    func testLosslessNestedConfigMergeAndConcurrentEditPreservation() throws {
        let initialJSON = """
        {
          "downloadDir": "/downloads",
          "maxRunning": 5,
          "proxy": { "enable": false, "scheme": "http", "host": "", "customFlag": true },
          "archive": { "autoExtract": false, "deleteAfterExtract": false, "passwords": ["secret"] },
          "api": { "token": "server-token" }
        }
        """
        let baseline = try JSONDecoder().decode(DownloaderStoreConfig.self, from: Data(initialJSON.utf8))
        var draft = baseline
        draft.maxRunning = 8
        var proxy = draft.proxy ?? DownloaderProxyConfig(enable: false)
        proxy.enable = true
        proxy.host = "127.0.0.1:7890"
        draft.proxy = proxy
        var archive = draft.archive ?? ArchiveConfig(autoExtract: false)
        archive.autoExtract = true
        draft.archive = archive

        // Simulate another client changing downloadDir on the server before we save.
        var freshServer = baseline
        freshServer.downloadDir = "/downloads/from-web-ui"

        let merged = freshServer.mergingModifiedTopLevelKeys(from: draft, baseline: baseline)
        XCTAssertEqual(merged.downloadDir, "/downloads/from-web-ui")
        XCTAssertEqual(merged.maxRunning, 8)
        XCTAssertEqual(merged.proxy?.enable, true)
        XCTAssertEqual(merged.proxy?.host, "127.0.0.1:7890")
        XCTAssertEqual(merged.rawJSON["proxy"]?["customFlag"], .bool(true))
        XCTAssertEqual(merged.archive?.autoExtract, true)
        XCTAssertEqual(merged.rawJSON["archive"]?["passwords"], .array([.string("secret")]))
        XCTAssertEqual(merged.rawJSON["api"], .object(["token": .string("server-token")]))
    }
}

final class HostURLAndFormattersTests: XCTestCase {
    func testHostURLNormalizer() throws {
        XCTAssertEqual(
            try HostURLNormalizer.normalizeString("  http://gopeed.test:9999/  "),
            "http://gopeed.test:9999"
        )
        XCTAssertEqual(
            try HostURLNormalizer.normalizeString("HTTPS://gopeed.test:8443/remote///"),
            "https://gopeed.test:8443/remote"
        )
        XCTAssertEqual(
            try HostURLNormalizer.normalize("https://gopeed.test").absoluteString,
            "https://gopeed.test"
        )

        assertNormalizationError("", expected: .emptyURL)
        assertNormalizationError("   \n\t ", expected: .emptyURL)
        assertNormalizationError("gopeed.test:9999", expected: .unsupportedScheme(""))
        assertNormalizationError("ftp://gopeed.test:9999", expected: .unsupportedScheme("ftp"))
        assertNormalizationError("https://", expected: .missingHost)
        assertNormalizationError("http://[invalid", expected: .invalidURL)
    }

    func testFormattersBytesSpeedDurationAndPercent() {
        let zeroBytes = Formatters.formatBytes(0)
        XCTAssertEqual(Formatters.formatBytes(-1024), zeroBytes)
        XCTAssertFalse(Formatters.formatBytes(1_048_576).isEmpty)
        XCTAssertFalse(Formatters.formatBytes(2_500_000_000).isEmpty)

        XCTAssertEqual(Formatters.formatSpeed(0), "0 B/s")
        XCTAssertEqual(Formatters.formatSpeed(-500), "0 B/s")
        XCTAssertEqual(Formatters.formatSpeed(1_048_576), "\(Formatters.formatBytes(1_048_576))/s")

        XCTAssertEqual(Formatters.formatDuration(nil), "--")
        XCTAssertEqual(Formatters.formatDuration(-10), "--")
        XCTAssertEqual(Formatters.formatDuration(.nan), "--")
        XCTAssertEqual(Formatters.formatDuration(.infinity), "--")
        XCTAssertEqual(Formatters.formatDuration(0.4), "0s")

        let twoMinutesFifteen = Formatters.formatDuration(135)
        XCTAssertNotEqual(twoMinutesFifteen, "--")
        XCTAssertTrue(twoMinutesFifteen.contains("2"))
        XCTAssertTrue(twoMinutesFifteen.contains("15"))

        let zeroPercent = Formatters.formatPercent(0)
        let fullPercent = Formatters.formatPercent(1)
        XCTAssertTrue(zeroPercent.contains("0"))
        XCTAssertTrue(fullPercent.contains("100"))
        XCTAssertEqual(Formatters.formatPercent(-0.25), zeroPercent)
        XCTAssertEqual(Formatters.formatPercent(1.75), fullPercent)
        XCTAssertEqual(Formatters.formatPercent(.nan), zeroPercent)

        let fractionalPercent = Formatters.formatPercent(0.625)
        XCTAssertTrue(fractionalPercent.contains("62"))
        XCTAssertTrue(fractionalPercent.contains("5"))
    }

    private func assertNormalizationError(
        _ rawInput: String,
        expected: HostURLValidationError,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertThrowsError(try HostURLNormalizer.normalize(rawInput), file: file, line: line) { error in
            XCTAssertEqual(error as? HostURLValidationError, expected, file: file, line: line)
        }
    }
}
