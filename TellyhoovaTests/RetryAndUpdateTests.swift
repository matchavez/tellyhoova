import XCTest
@testable import Tellyhoova

final class RetryRulesTests: XCTestCase {

    func testRetriesOnRandom403() {
        let lines = ["ERROR: unable to download video data: HTTP Error 403: Forbidden"]
        XCTAssertTrue(DownloadManager.isRetryable(errorLines: lines))
    }

    func testRetriesOnRateLimitServerErrorAndTimeout() {
        XCTAssertTrue(DownloadManager.isRetryable(errorLines: ["ERROR: HTTP Error 429: Too Many Requests"]))
        XCTAssertTrue(DownloadManager.isRetryable(errorLines: ["ERROR: HTTP Error 503: Service Unavailable"]))
        XCTAssertTrue(DownloadManager.isRetryable(errorLines: ["ERROR: The read operation timed out"]))
        XCTAssertTrue(DownloadManager.isRetryable(errorLines: ["ERROR: Connection reset by peer"]))
    }

    func testDoesNotRetryPermanentErrors() {
        XCTAssertFalse(DownloadManager.isRetryable(errorLines: ["ERROR: [youtube] abc: Video unavailable"]))
        XCTAssertFalse(DownloadManager.isRetryable(errorLines: ["ERROR: [youtube] abc: Private video. Sign in if you've been granted access"]))
        XCTAssertFalse(DownloadManager.isRetryable(errorLines: ["ERROR: Requested format is not available"]))
        XCTAssertFalse(DownloadManager.isRetryable(errorLines: ["ERROR: HTTP Error 404: Not Found"]))
        XCTAssertFalse(DownloadManager.isRetryable(errorLines: []))
    }

    @MainActor
    func testRetryLimitIsThree() {
        let delays = DownloadManager.retryDelays
        XCTAssertEqual(delays.count, 3)
        XCTAssertEqual(delays, delays.sorted())
    }

    func test403IsRetriedOnceOnly() {
        // A 403 for a geo-blocked or members-only video never clears, so do not make
        // the user wait through three countdowns for it.
        XCTAssertEqual(DownloadManager.retryLimit(errorLines: ["ERROR: unable to download video data: HTTP Error 403: Forbidden"]), 1)
        XCTAssertEqual(DownloadManager.retryLimit(errorLines: ["ERROR: HTTP Error 429: Too Many Requests"]), 3)
        XCTAssertEqual(DownloadManager.retryLimit(errorLines: ["ERROR: The read operation timed out"]), 3)
    }

    func test403HintDoesNotPromiseThatUpdatingFixesIt() {
        XCTAssertTrue(DownloadManager.forbiddenHint.contains("may need a newer yt-dlp"))
        XCTAssertFalse(DownloadManager.forbiddenHint.contains("blocked by the site"))
    }

    func testOnly403SuggestsUpdatingYtdlp() {
        XCTAssertTrue(DownloadManager.suggestsUpdate(errorLines: ["ERROR: unable to download video data: HTTP Error 403: Forbidden"]))
        XCTAssertFalse(DownloadManager.suggestsUpdate(errorLines: ["ERROR: HTTP Error 429: Too Many Requests"]))
    }

    func testFailureSummaryStripsErrorPrefix() {
        XCTAssertEqual(
            DownloadManager.failureSummary(["[download] x", "ERROR: HTTP Error 403: Forbidden"]),
            "HTTP Error 403: Forbidden"
        )
        XCTAssertEqual(DownloadManager.failureSummary([]), "Download failed")
    }
}

@MainActor
final class InstallLaunchFailureTests: XCTestCase {

    func testUpdateWithAnUnlaunchableYtdlpFailsWithoutCrashing() async throws {
        // yt-dlp outside a Homebrew Cellar is updated with "yt-dlp -U", which goes
        // through runInstall. Before the fix this read terminationStatus on a process
        // that never launched.
        let settings = AppSettings.shared
        let savedPath = settings.ytdlpPath
        defer { settings.ytdlpPath = savedPath }
        let path = try makeUnlaunchableExecutable()
        defer { try? FileManager.default.removeItem(atPath: path) }
        settings.ytdlpPath = path

        let deps = DependencyManager.shared
        await deps.updateYtdlp()

        XCTAssertTrue(deps.ytdlpUpdateFailed)
        XCTAssertFalse(deps.isInstalling)
        XCTAssertTrue(deps.installLog.contains { $0.hasPrefix("[err] Failed to launch") })
        XCTAssertFalse(deps.installLog.contains { $0.hasPrefix("✗ Exited with code") })
    }
}

final class YtdlpButtonTests: XCTestCase {

    func testButtonOnlyUpdatesWhenAnUpdateIsKnown() {
        XCTAssertEqual(DependencyManager.ytdlpButtonAction(ytdlpMissing: true, updateAvailable: false), .install)
        XCTAssertEqual(DependencyManager.ytdlpButtonAction(ytdlpMissing: false, updateAvailable: true), .update)
        // "Check for update" must not run brew upgrade or yt-dlp -U.
        XCTAssertEqual(DependencyManager.ytdlpButtonAction(ytdlpMissing: false, updateAvailable: false), .check)
    }

    @MainActor
    func testCheckForUpdateInstallsNothing() async {
        let deps = DependencyManager.shared
        deps.installLog = ["sentinel"]
        await deps.checkForYtdlpUpdate()
        XCTAssertEqual(deps.installLog, ["sentinel"], "no install command ran")
        XCTAssertFalse(deps.isInstalling)
        XCTAssertFalse(deps.isCheckingYtdlpLatest)
        XCTAssertFalse(deps.ytdlpUpdateFailed)
        XCTAssertTrue(deps.ytdlpUpdateMessage != nil || deps.ytdlpUpdateAvailable)
        deps.installLog = []
    }
}

final class UpdateMessageTests: XCTestCase {

    func testSelfUpdateNeverBlamesHomebrew() {
        let r = DependencyManager.updateResult(succeeded: true, usedHomebrew: false,
                                               stillBehindLatest: "2026.11.20", oldVersion: "2026.10.26", newVersion: "2026.10.26")
        XCTAssertFalse(r.message.contains("Homebrew"))
        XCTAssertTrue(r.failed)
    }

    func testHomebrewLagIsNotAFailure() {
        let r = DependencyManager.updateResult(succeeded: true, usedHomebrew: true,
                                               stillBehindLatest: "2026.11.20", oldVersion: "2026.10.26", newVersion: "2026.10.26")
        XCTAssertEqual(r.message, "2026.11.20 is not in Homebrew yet. Try again later.")
        XCTAssertFalse(r.failed)
    }

    func testOtherOutcomes() {
        XCTAssertEqual(DependencyManager.updateResult(succeeded: false, usedHomebrew: true, stillBehindLatest: nil,
                                                      oldVersion: nil, newVersion: nil).message, "Update failed. See details.")
        XCTAssertEqual(DependencyManager.updateResult(succeeded: true, usedHomebrew: false, stillBehindLatest: nil,
                                                      oldVersion: "2026.10.26", newVersion: "2026.11.20").message, "Updated to 2026.11.20.")
        XCTAssertEqual(DependencyManager.updateResult(succeeded: true, usedHomebrew: true, stillBehindLatest: nil,
                                                      oldVersion: "2026.11.20", newVersion: "2026.11.20").message, "Already up to date.")
    }
}

final class OutputLineSplitterTests: XCTestCase {

    func testLineCutAcrossTwoReadsComesOutWhole() {
        var splitter = OutputLineSplitter()
        XCTAssertEqual(splitter.append(Data("[download] Dest".utf8)), [])
        XCTAssertEqual(splitter.append(Data("ination: a.mp4\nERROR: HTT".utf8)), ["[download] Destination: a.mp4"])
        XCTAssertEqual(splitter.append(Data("P Error 403: Forbidden\n".utf8)), ["ERROR: HTTP Error 403: Forbidden"])
        XCTAssertEqual(splitter.finish(), [])
    }

    func testMultiByteCharacterCutAcrossReadsIsKept() {
        // Before the fix, a read that ended inside the two bytes of "ā" failed to decode
        // and the whole chunk was dropped.
        let bytes = Array("ERROR: Māori title\n".utf8)
        let cut = bytes.firstIndex(of: 0xC4)! + 1
        var splitter = OutputLineSplitter()
        XCTAssertEqual(splitter.append(Data(bytes[..<cut])), [])
        XCTAssertEqual(splitter.append(Data(bytes[cut...])), ["ERROR: Māori title"])
    }

    func testSeveralLinesInOneReadAndCarriageReturns() {
        var splitter = OutputLineSplitter()
        XCTAssertEqual(splitter.append(Data("one\r\n\ntwo\nthr".utf8)), ["one", "two"])
        XCTAssertEqual(splitter.finish(), ["thr"])
        XCTAssertEqual(splitter.finish(), [])
    }

    func testInvalidBytesDoNotDropTheLine() {
        var splitter = OutputLineSplitter()
        var data = Data("bad ".utf8)
        data.append(0xFF)
        data.append(contentsOf: Array(" byte\n".utf8))
        let lines = splitter.append(data)
        XCTAssertEqual(lines.count, 1)
        XCTAssertTrue(lines[0].hasPrefix("bad "))
        XCTAssertTrue(lines[0].hasSuffix(" byte"))
    }
}

final class VersionCompareTests: XCTestCase {

    func testNewerAcrossMonthsWithAndWithoutPadding() {
        // yt-dlp prints 2026.07.04, Homebrew and GitHub use 2026.7.4.
        XCTAssertTrue(DependencyManager.isVersion("2026.10.26", newerThan: "2026.07.04"))
        XCTAssertTrue(DependencyManager.isVersion("2026.10.26", newerThan: "2026.7.4"))
    }

    func testSameVersionIsNotNewer() {
        XCTAssertFalse(DependencyManager.isVersion("2026.07.04", newerThan: "2026.7.4"))
    }

    func testOlderIsNotNewer() {
        XCTAssertFalse(DependencyManager.isVersion("2026.7.4", newerThan: "2026.10.26"))
    }

    func testPatchSuffixCounts() {
        // yt-dlp sometimes ships a fourth part, e.g. 2026.10.26.1.
        XCTAssertTrue(DependencyManager.isVersion("2026.10.26.1", newerThan: "2026.10.26"))
    }
}

// MARK: - Download, queue, retry and update paths with a fake yt-dlp

/// Writes a small shell script that stands in for yt-dlp, so the download, queue, retry
/// and update paths run with no network and no real yt-dlp. The script sees its last
/// argument (the URL) as $last, and writes its notes to files named "<script>.<suffix>".
/// The shebang goes through env, so the Pillow check finds no interpreter file and skips it.
func makeFakeYtdlp(_ body: String) throws -> String {
    let path = FileManager.default.temporaryDirectory
        .appendingPathComponent("tellyhoova-fake-ytdlp-\(UUID().uuidString)").path
    let script = "#!/usr/bin/env sh\nfor a in \"$@\"; do last=\"$a\"; done\n" + body + "\n"
    try Data(script.utf8).write(to: URL(fileURLWithPath: path))
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path)
    return path
}

/// The lines a fake yt-dlp wrote to "<script>.<suffix>", or [] if it wrote none.
func fakeYtdlpLines(_ path: String, _ suffix: String) -> [String] {
    guard let text = try? String(contentsOfFile: path + "." + suffix, encoding: .utf8) else { return [] }
    return text.split(separator: "\n").map(String.init)
}

func removeFakeYtdlp(_ path: String) {
    for suffix in ["", ".runs", ".order", ".args", ".calls", ".version", ".failed-once"] {
        try? FileManager.default.removeItem(atPath: path + suffix)
    }
}

@MainActor
final class DownloadFlowTests: XCTestCase {

    private let manager = DownloadManager.shared
    private var savedPath = ""
    private var savedNotifications = true
    private var stubs: [String] = []
    private var items: [DownloadItem] = []

    override func setUp() async throws {
        try await super.setUp()
        let settings = AppSettings.shared
        savedPath = settings.ytdlpPath
        savedNotifications = settings.notificationsEnabled
        // No banner or Glass sound from a test run.
        settings.notificationsEnabled = false
        DependencyManager.shared.isInstalling = false
        // Start from an idle queue, so an item from another test cannot get in the way.
        let manager = self.manager
        let idle = await waitUntil(seconds: 30) { !manager.hasActive && manager.pendingCount == 0 }
        XCTAssertTrue(idle, "the download queue was not idle before the test")
    }

    override func tearDown() async throws {
        for item in items where !item.status.isTerminal { manager.cancel(item: item) }
        _ = await waitUntil(seconds: 10) { items.allSatisfy { $0.status.isTerminal } }
        for item in items { manager.remove(item: item) }
        let settings = AppSettings.shared
        settings.ytdlpPath = savedPath
        settings.notificationsEnabled = savedNotifications
        for stub in stubs { removeFakeYtdlp(stub) }
        try await super.tearDown()
    }

    /// Points the app at a fake yt-dlp for this test.
    private func useFakeYtdlp(_ body: String) throws -> String {
        let path = try makeFakeYtdlp(body)
        stubs.append(path)
        AppSettings.shared.ytdlpPath = path
        return path
    }

    private func queueURL(_ url: String) throws -> DownloadItem {
        manager.enqueue(url)
        let item = try XCTUnwrap(manager.queue.last)
        XCTAssertEqual(item.url, url)
        items.append(item)
        return item
    }

    // MARK: Download start

    func testMissingYtdlpFailsWithTheInstallHint() async throws {
        let path = FileManager.default.temporaryDirectory
            .appendingPathComponent("tellyhoova-no-ytdlp-\(UUID().uuidString)").path
        AppSettings.shared.ytdlpPath = path
        let item = try queueURL("https://example.com/watch?v=missing")

        let finished = await waitUntil { item.status.isTerminal }
        XCTAssertTrue(finished)
        XCTAssertEqual(item.status, .failed("yt-dlp not found at \(path). Install via Homebrew: brew install yt-dlp"))
        XCTAssertEqual(item.statusText, "yt-dlp missing")
        XCTAssertFalse(item.log.contains { $0.hasPrefix("$ yt-dlp") }, "nothing was launched")
    }

    func testPlaylistCheckReadsTheCountAndEndsOptionsBeforeTheURL() async throws {
        let stub = try useFakeYtdlp(#"""
        printf '%s\n' "$@" > "$0.args"
        case "$last" in
          *list=big*) echo 12 ;;
          *) echo 1 ;;
        esac
        """#)
        let big = "https://example.com/watch?v=a&list=big"
        let count = await manager.checkPlaylist(url: big)
        XCTAssertEqual(count, 12)
        let args = fakeYtdlpLines(stub, "args")
        XCTAssertEqual(Array(args.suffix(2)), ["--", big])
        XCTAssertTrue(args.contains("--flat-playlist"))

        let single = await manager.checkPlaylist(url: "https://example.com/watch?v=one")
        XCTAssertNil(single, "one item is a plain download, not a playlist")
    }

    func testSuccessfulDownloadCompletesAndKeepsProgressLinesOutOfTheLog() async throws {
        _ = try useFakeYtdlp(#"""
        echo "[download] Destination: clip.mp4"
        echo "[download]  50.0% of 1.00MiB at 1.00MiB/s ETA 00:01"
        echo "[download] 100% of 1.00MiB in 00:01"
        exit 0
        """#)
        let item = try queueURL("https://example.com/watch?v=ok")

        let finished = await waitUntil { item.status.isTerminal }
        XCTAssertTrue(finished)
        XCTAssertEqual(item.status, .completed)
        XCTAssertEqual(item.statusText, "Done")
        XCTAssertEqual(item.progress, 1.0, accuracy: 0.0001)
        XCTAssertEqual(item.filename, "clip.mp4")
        XCTAssertTrue(item.log.contains("[download] Destination: clip.mp4"))
        // Progress ticks move the bar only. Kept in the log, they grew memory without limit (1.0.3).
        XCTAssertFalse(item.log.contains { $0.contains("[download]") && $0.contains("%") })
        XCTAssertFalse(manager.hasActive)
    }

    // MARK: Queue

    func testQueueRunsOneItemAtATimeInOrder() async throws {
        let stub = try useFakeYtdlp(#"""
        echo "$last" >> "$0.order"
        /bin/sleep 1
        exit 0
        """#)
        let first = try queueURL("https://example.com/watch?v=first")
        let second = try queueURL("https://example.com/watch?v=second")

        let started = await waitUntil { first.status == .downloading }
        XCTAssertTrue(started)
        XCTAssertEqual(second.status, .queued, "the second item waits while the first runs")

        let finished = await waitUntil(seconds: 15) { first.status.isTerminal && second.status.isTerminal }
        XCTAssertTrue(finished)
        XCTAssertEqual(first.status, .completed)
        XCTAssertEqual(second.status, .completed)
        XCTAssertEqual(fakeYtdlpLines(stub, "order"), [first.url, second.url])
    }

    // MARK: Failure messages

    func testFailureShowsTheLastErrorLineOrElseTheExitCode() async throws {
        let stub = try useFakeYtdlp(#"""
        echo run >> "$0.runs"
        case "$last" in
          *noerror*) exit 2 ;;
        esac
        echo "WARNING: [youtube] abc: some formats are missing" >&2
        echo "ERROR: [youtube] abc: Video unavailable" >&2
        exit 1
        """#)
        let gone = try queueURL("https://example.com/watch?v=gone")
        let quiet = try queueURL("https://example.com/watch?v=noerror")

        let finished = await waitUntil { gone.status.isTerminal && quiet.status.isTerminal }
        XCTAssertTrue(finished)

        XCTAssertEqual(gone.status, .failed("ERROR: [youtube] abc: Video unavailable"))
        XCTAssertEqual(gone.status.failureDetail, "[youtube] abc: Video unavailable")
        XCTAssertEqual(gone.statusText, "Failed")
        XCTAssertTrue(gone.log.contains("[err] ERROR: [youtube] abc: Video unavailable"))

        XCTAssertEqual(quiet.status, .failed("Exit code 2"))
        XCTAssertEqual(quiet.statusText, "Failed")

        // A permanent error is not retried: each item ran once.
        XCTAssertEqual(fakeYtdlpLines(stub, "runs").count, 2)
        XCTAssertFalse(gone.log.contains { $0.hasPrefix("[retry]") })
    }

    // MARK: Retry and cancel

    func testTemporaryErrorIsRetriedAndThenSucceeds() async throws {
        let stub = try useFakeYtdlp(#"""
        echo run >> "$0.runs"
        if [ ! -f "$0.failed-once" ]; then
          : > "$0.failed-once"
          echo "ERROR: HTTP Error 429: Too Many Requests" >&2
          exit 1
        fi
        exit 0
        """#)
        let item = try queueURL("https://example.com/watch?v=flaky")

        let finished = await waitUntil(seconds: 20) { item.status.isTerminal }
        XCTAssertTrue(finished)
        XCTAssertEqual(item.status, .completed)
        XCTAssertEqual(item.statusText, "Done (after 1 retry)")
        XCTAssertEqual(fakeYtdlpLines(stub, "runs").count, 2)
        XCTAssertTrue(item.log.contains("[retry] HTTP Error 429: Too Many Requests. Retry 1 of 3 in 3s."))
    }

    func testForbiddenErrorGetsOneRetryThenTheUpdateHint() async throws {
        // Note: this path also starts a background GitHub version check. The test does not wait
        // for it or depend on it, so it passes with or without a network.
        let stub = try useFakeYtdlp(#"""
        echo run >> "$0.runs"
        echo "ERROR: unable to download video data: HTTP Error 403: Forbidden" >&2
        exit 1
        """#)
        let item = try queueURL("https://example.com/watch?v=forbidden")

        let finished = await waitUntil(seconds: 20) { item.status.isTerminal }
        XCTAssertTrue(finished)
        XCTAssertEqual(item.status, .failed("ERROR: unable to download video data: HTTP Error 403: Forbidden"))
        XCTAssertEqual(item.statusText, DownloadManager.forbiddenHint)
        XCTAssertEqual(fakeYtdlpLines(stub, "runs").count, 2, "a 403 gets one retry, not three")
        XCTAssertTrue(item.log.contains("[retry] unable to download video data: HTTP Error 403: Forbidden. Retry 1 of 1 in 3s."))
    }

    func testCancelDuringTheRetryWaitStopsAndShowsCancelled() async throws {
        let stub = try useFakeYtdlp(#"""
        echo run >> "$0.runs"
        echo "ERROR: HTTP Error 429: Too Many Requests" >&2
        exit 1
        """#)
        let item = try queueURL("https://example.com/watch?v=cancelwait")

        let waiting = await waitUntil { item.statusText.hasPrefix("Retry 1 of 3 in") }
        XCTAssertTrue(waiting)
        manager.cancel(item: item)

        let finished = await waitUntil { item.status.isTerminal }
        XCTAssertTrue(finished)
        XCTAssertEqual(item.status, .cancelled)
        XCTAssertEqual(item.statusText, "Cancelled")
        XCTAssertEqual(fakeYtdlpLines(stub, "runs").count, 1, "no second attempt after the cancel")
    }

    func testCancellingARunningDownloadShowsCancelledNotFailed() async throws {
        let stub = try useFakeYtdlp(#"""
        echo run >> "$0.runs"
        exec /bin/sleep 30
        """#)
        let item = try queueURL("https://example.com/watch?v=long")

        let running = await waitUntil { !fakeYtdlpLines(stub, "runs").isEmpty }
        XCTAssertTrue(running)
        manager.cancel(item: item)

        let finished = await waitUntil { item.status.isTerminal }
        XCTAssertTrue(finished, "yt-dlp was stopped, not left to run for 30 seconds")
        XCTAssertEqual(item.status, .cancelled)
        XCTAssertEqual(item.statusText, "Cancelled")
        XCTAssertEqual(fakeYtdlpLines(stub, "runs").count, 1)
        let idle = await waitUntil { !manager.hasActive }
        XCTAssertTrue(idle)
    }
}

@MainActor
final class YtdlpSelfUpdateTests: XCTestCase {

    func testSelfUpdateRunsDashUOnlyWhenNoInstallIsRunning() async throws {
        // Note: updateYtdlp ends with a GitHub version check. The fake reports 9999.12.31,
        // which no real release passes, so the result is the same with or without a network.
        let settings = AppSettings.shared
        let deps = DependencyManager.shared
        let savedPath = settings.ytdlpPath
        let stub = try makeFakeYtdlp(#"""
        case "$1" in
          --version) if [ -f "$0.version" ]; then /bin/cat "$0.version"; else echo 2026.01.01; fi ;;
          -U) printf '%s\n' "$@" >> "$0.calls"; echo 9999.12.31 > "$0.version"; echo "Updated yt-dlp to 9999.12.31" ;;
        esac
        exit 0
        """#)
        defer {
            settings.ytdlpPath = savedPath
            removeFakeYtdlp(stub)
        }
        settings.ytdlpPath = stub
        // Known start: version 2026.01.01, no Pillow (so no Pillow reinstall), no known latest.
        deps.ytdlp = .ok(detail: "v2026.01.01")
        deps.pillow = .missing
        deps.ytdlpLatest = nil

        // While an install runs, the update must not start.
        deps.isInstalling = true
        deps.installLog = ["sentinel"]
        await deps.updateYtdlp()
        XCTAssertEqual(deps.installLog, ["sentinel"])
        XCTAssertFalse(deps.isUpdatingYtdlp)
        XCTAssertTrue(fakeYtdlpLines(stub, "calls").isEmpty, "yt-dlp -U did not run")
        deps.isInstalling = false

        // yt-dlp outside a Homebrew Cellar updates itself with -U.
        await deps.updateYtdlp()
        XCTAssertEqual(fakeYtdlpLines(stub, "calls"), ["-U"])
        XCTAssertTrue(deps.installLog.contains("✓ Done"))
        XCTAssertEqual(deps.ytdlpInstalledVersion, "9999.12.31")
        XCTAssertEqual(deps.ytdlpUpdateMessage, "Updated to 9999.12.31.")
        XCTAssertFalse(deps.ytdlpUpdateFailed)
        XCTAssertFalse(deps.isInstalling)
        XCTAssertFalse(deps.isUpdatingYtdlp)

        // Put the real yt-dlp state back for the rest of the run.
        settings.ytdlpPath = savedPath
        deps.ytdlpUpdateMessage = nil
        await deps.checkAll()
    }
}
