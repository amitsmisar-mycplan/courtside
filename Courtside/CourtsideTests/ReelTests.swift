import AVFoundation
import SwiftData
import XCTest
@testable import Courtside

/// Saves to a copy the test can inspect after the session has removed its file.
private final class KeepingPhotos: PhotoLibrarySaving, @unchecked Sendable {
    var access: PhotoAccess = .granted
    var saved: [URL] = []

    func requestAddAccess() async -> PhotoAccess { access }

    func saveVideo(at url: URL) async throws {
        let copy = FileManager.default.temporaryDirectory.appendingPathComponent("saved-reel-\(UUID().uuidString).mov")
        try FileManager.default.copyItem(at: url, to: copy)
        saved.append(copy)
    }
}

private final class CountingSharer: FileSharing {
    var shared: [URL] = []
    func share(_ url: URL) async { shared.append(url) }
}

/// Highlight reels and recaps (decision 0038): order, length, slow mo, missing clips, music, cancel,
/// recaps across game sources, and the 9:16 path's use of saved motion scans. Real exports, small clips.
@MainActor
final class ReelTests: XCTestCase {
    private var files: [URL] = []
    private var clipIDs: [UUID] = []
    private var photos = KeepingPhotos()
    /// One game unless a test says otherwise, so the default order is by time.
    private let sameGame = UUID()

    override func setUp() async throws {
        StorageManager.prepareDirectories()
        photos = KeepingPhotos()
    }

    override func tearDown() async throws {
        files.forEach { try? FileManager.default.removeItem(at: $0) }
        photos.saved.forEach { try? FileManager.default.removeItem(at: $0) }
        clipIDs.forEach(StorageManager.removeMotionScans(forClipID:))
        clipIDs.forEach(StorageManager.removeThumbnail(forClipID:))
    }

    // MARK: Helpers

    /// A clip file in the app's Clips folder, one gray level throughout.
    private func makeClipFile(seconds: Int, gray: Int32, size: CGSize = CGSize(width: 320, height: 180),
                              tone: Bool = false, transform: CGAffineTransform = .identity) async throws -> String {
        let filename = "reeltest-\(UUID().uuidString).mov"
        let url = StorageManager.clipURL(filename: filename)
        files.append(url)
        try await TestMedia.makeVideo(at: url, seconds: seconds, fps: 30, transform: transform, size: size, gray: gray, withTone: tone)
        return filename
    }

    private func item(
        _ filename: String, seconds: Double, game: UUID? = nil, title: String = "Eagles vs Lakers", date: Date = .now,
        tournament: String? = nil, part: Int = 0, start: Double = 0, slowMo: (String, Double)? = nil,
        label: LabelStep.LabelText? = nil
    ) -> ReelItem {
        let id = UUID()
        clipIDs.append(id)
        return ReelItem(clipID: id, gameID: game ?? sameGame, gameTitle: title, gameDate: date, tournament: tournament, partIndex: part,
                        startSeconds: start, clipFilename: filename, duration: seconds, slowMoFilename: slowMo?.0,
                        slowMoDuration: slowMo?.1, label: label)
    }

    private func session(_ items: [ReelItem], kind: ReelSession.Kind = .game, scan: @escaping ReelSession.Scan = { _, _ in [] }) -> ReelSession {
        ReelSession(kind: kind, items: items, photos: photos, sharer: CountingSharer(), scan: scan)
    }

    private func export(_ session: ReelSession) async throws -> URL {
        let plan = try await session.plan(for: session.items)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("reel-test-\(UUID().uuidString).mov")
        files.append(url)
        try await ClipExtractor.exportReel(plan, to: url) { _ in }
        return url
    }

    private func duration(of url: URL) async throws -> Double {
        try await AVURLAsset(url: url).load(.duration).seconds
    }

    /// Mean gray (0...255) of a patch in the middle of the frame at `seconds`.
    private func centerGray(_ url: URL, at seconds: Double) async throws -> Double {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        let image = try await generator.image(at: CMTime(seconds: seconds, preferredTimescale: 600)).image
        let (width, height) = (image.width, image.height)
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let context = CGContext(data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        var sum = 0.0, count = 0.0
        for y in (height / 2 - 8)..<(height / 2 + 8) {
            for x in (width / 2 - 8)..<(width / 2 + 8) {
                let offset = (y * width + x) * 4
                sum += (Double(pixels[offset]) + Double(pixels[offset + 1]) + Double(pixels[offset + 2])) / 3
                count += 1
            }
        }
        return sum / count
    }

    private var reelExportsLeft: [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: StorageManager.exportsDirectory.path)) ?? [])
            .filter { $0.hasPrefix("reel-") }
    }

    // MARK: Plan and arrangement

    func testZoomDefaultsWideAndIsRememberedAcrossReelsAndRecaps() throws {
        let name = "reel-zoom-\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        XCTAssertEqual(ReelSettings.lastZoom(defaults: defaults), .wide)
        let reel = ReelSession(kind: .game, items: [], rememberZoom: {
            ReelSettings.rememberZoom($0, defaults: defaults)
        })
        XCTAssertEqual(reel.zoom, .wide)
        for preset in FramingPreset.allCases {
            reel.zoom = preset
            let recap = ReelSession(kind: .recap, items: [], zoom: ReelSettings.lastZoom(defaults: defaults))
            XCTAssertEqual(recap.zoom, preset)
            XCTAssertEqual(recap.format, .wide, "Zoom does not change the aspect ratio")
        }
        defaults.set("unknown", forKey: ReelSettings.zoomKey)
        XCTAssertEqual(ReelSettings.lastZoom(defaults: defaults), .wide)
    }

    func testSelectedZoomReframesCachedScansForBothReelKinds() async throws {
        let size = CGSize(width: 1920, height: 1080)
        let filename = try await makeClipFile(seconds: 1, gray: 120, size: size)
        let clip = item(filename, seconds: 1)
        let samples = stride(from: 0.0, through: 1.0, by: 0.25).map {
            MotionSample(time: $0, x: 0.2 + 0.6 * $0, y: 0.5)
        }
        StorageManager.saveMotionScan(samples, forClipID: clip.clipID, source: clip.source)
        for kind in [ReelSession.Kind.game, .recap] {
            let reel = session([clip], kind: kind) { _, _ in
                XCTFail("Changing zoom must reuse the existing scan")
                return []
            }
            reel.format = .tall
            var zooms: [Double] = []
            for preset in FramingPreset.allCases {
                reel.zoom = preset
                let plan = try await reel.plan(for: reel.items)
                let framing = try XCTUnwrap(plan.segments[0].framing)
                zooms.append(framing.zoom)
                XCTAssertEqual(framing.zoom, preset.zoom(videoSize: size), accuracy: 0.0001)
            }
            XCTAssertLessThan(zooms[0], zooms[1])
            XCTAssertLessThan(zooms[1], zooms[2])
        }
        XCTAssertEqual(StorageManager.loadMotionScan(forClipID: clip.clipID, source: clip.source), samples)
    }

    func testZoomDoesNotCropLandscapeFormatOrPortraitSources() async throws {
        let landscape = item(try await makeClipFile(seconds: 1, gray: 120), seconds: 1)
        let portrait = item(try await makeClipFile(seconds: 1, gray: 180, size: CGSize(width: 180, height: 320)), seconds: 1)
        let reel = session([landscape, portrait]) { _, _ in
            XCTFail("No scan is needed for 16:9 or portrait sources")
            return []
        }
        reel.zoom = .tight
        let wide = try await reel.plan(for: reel.items)
        XCTAssertTrue(wide.segments.allSatisfy { $0.framing == nil && $0.aimPath == nil })
        reel.format = .tall
        let tall = try await reel.plan(for: [portrait])
        XCTAssertNil(tall.segments[0].framing)
        XCTAssertNil(tall.segments[0].aimPath)
        XCTAssertEqual(reel.zoom, .tight)
    }

    func testTightFallsBackFor720pSlowMoAndKeepsLabelsAndBanner() async throws {
        let original = try await makeClipFile(seconds: 1, gray: 120, size: CGSize(width: 1920, height: 1080))
        let small = CGSize(width: 1280, height: 720)
        let slow = try await makeClipFile(seconds: 2, gray: 180, size: small, tone: true)
        let tag = PlayerLowerThird(name: "Sam", number: "00", colorName: "blue")
        let label = LabelStep.LabelText(team: "Eagles", opponent: "Lakers", tournament: nil)
        let id = UUID()
        clipIDs.append(id)
        let clip = ReelItem(clipID: id, gameID: sameGame, gameTitle: "Eagles", gameDate: .now,
                            startSeconds: 0, clipFilename: original, duration: 1,
                            slowMoFilename: slow, slowMoDuration: 2, label: label, playerLowerThird: tag)
        let reel = session([clip], kind: .recap) { _, _ in throw CocoaError(.fileReadUnknown) }
        reel.format = .tall
        reel.zoom = .tight
        reel.setSlowMo(true, for: id)
        let plan = try await reel.plan(for: reel.items)
        let segment = try XCTUnwrap(plan.segments.first)
        XCTAssertEqual(segment.source, StorageManager.clipURL(filename: slow))
        XCTAssertEqual(segment.label, label)
        XCTAssertEqual(segment.playerLowerThird, tag)
        XCTAssertEqual(try XCTUnwrap(segment.framing).zoom, FramingPreset.medium.zoom(videoSize: small), accuracy: 0.0001)
        XCTAssertNil(segment.aimPath, "A failed scan stays centered at the resolution-safe zoom")
        let output = try await export(reel)
        let length = try await duration(of: output)
        XCTAssertEqual(length, 3.5, accuracy: 0.1, "Uses the slow file once, plus the opening card")
        let audio = try await AVURLAsset(url: output).loadTracks(withMediaType: .audio)
        XCTAssertFalse(audio.isEmpty)
    }

    func testAllPresetsReachRenderedVerticalReelFrames() async throws {
        let size = CGSize(width: 1920, height: 1080)
        let filename = "reeltest-\(UUID()).mov"
        let source = StorageManager.clipURL(filename: filename)
        files.append(source)
        try await BandedVideo.make(at: source, size: size, seconds: 1)
        let reel = session([item(filename, seconds: 1)])
        reel.format = .tall
        reel.showsTitle = false
        for preset in FramingPreset.allCases {
            reel.zoom = preset
            let output = try await export(reel)
            let frame = try await DecodedFrame(of: output, at: 0.5)
            XCTAssertEqual(frame.width, 1080)
            XCTAssertEqual(frame.height, 1920)
            let share = FramingPreset.widthShare(zoom: preset.zoom(videoSize: size), videoSize: size)
            for fraction in [0.09, 0.29, 0.71, 0.91] {
                let sourceX = 0.5 + (fraction - 0.5) * share
                let band = min(7, Int(sourceX * 8))
                XCTAssertEqual(frame.gray(x: Int(fraction * 1080), y: 960), BandedVideo.level(band), accuracy: 12,
                               "\(preset) must reach the actual exported crop")
            }
        }
    }


    func testCanvasFollowsFormatAndExportQuality() {
        let uhd = CGSize(width: 3840, height: 2160), small = CGSize(width: 320, height: 180), portrait = CGSize(width: 1080, height: 1920)
        XCTAssertEqual(ReelPlan.canvas(format: .tall, sourceSizes: [uhd], maxLongSide: nil), CGSize(width: 1080, height: 1920))
        XCTAssertEqual(ReelPlan.canvas(format: .wide, sourceSizes: [small, uhd], maxLongSide: nil), CGSize(width: 3840, height: 2160))
        XCTAssertEqual(ReelPlan.canvas(format: .wide, sourceSizes: [uhd], maxLongSide: 1920), CGSize(width: 1920, height: 1080))
        XCTAssertEqual(ReelPlan.canvas(format: .wide, sourceSizes: [small], maxLongSide: 1920), CGSize(width: 1280, height: 720))
        XCTAssertEqual(ReelPlan.canvas(format: .wide, sourceSizes: [portrait], maxLongSide: nil), CGSize(width: 1920, height: 1080))
    }

    func testDefaultOrderIsGameDateThenPartThenTime() {
        let early = Date(timeIntervalSince1970: 1_000), late = Date(timeIntervalSince1970: 2_000)
        let gameA = UUID(), gameB = UUID()
        let a2 = item("a2", seconds: 5, game: gameA, date: early, part: 1, start: 10)
        let a1 = item("a1", seconds: 5, game: gameA, date: early, part: 0, start: 300)
        let a0 = item("a0", seconds: 5, game: gameA, date: early, part: 0, start: 20)
        let b0 = item("b0", seconds: 5, game: gameB, date: late, part: 0, start: 5)
        let reel = session([b0, a2, a1, a0], kind: .recap)
        XCTAssertEqual(reel.items.map(\.clipFilename), ["a0", "a1", "a2", "b0"])
    }

    func testReorderRemoveAndRepickKeepTheArrangedOrder() {
        let date = Date(timeIntervalSince1970: 1_000)
        let one = item("one", seconds: 5, date: date, start: 1), two = item("two", seconds: 5, date: date, start: 2)
        let three = item("three", seconds: 5, date: date, start: 3), four = item("four", seconds: 5, date: date, start: 4)
        let reel = session([one, two, three])
        reel.move(fromOffsets: IndexSet(integer: 2), toOffset: 0)
        XCTAssertEqual(reel.items.map(\.clipFilename), ["three", "one", "two"])
        reel.remove(one.id)
        XCTAssertEqual(reel.items.map(\.clipFilename), ["three", "two"])
        // Picking again: kept clips stay where they are, new ones follow in game order.
        reel.setPicked([two, three, four])
        XCTAssertEqual(reel.items.map(\.clipFilename), ["three", "two", "four"])
        reel.remove(atOffsets: IndexSet(integer: 0))
        XCTAssertEqual(reel.items.map(\.clipFilename), ["two", "four"])
    }

    func testLengthIsClipsPlusCardsAndWarnsOnlyPastTheSoftLimit() {
        let clips = (0..<4).map { item("c\($0)", seconds: 13.5, start: Double($0)) }
        let reel = session(clips)
        reel.chooseEndCard(.snagPlay)
        XCTAssertEqual(reel.totalLength, 4 * 13.5 + 1.5 + 1.5, accuracy: 0.001)
        XCTAssertFalse(reel.isLong)
        reel.showsTitle = false
        XCTAssertEqual(reel.totalLength, 4 * 13.5 + 1.5, accuracy: 0.001)
        reel.setPicked(clips + [item("c5", seconds: 10, start: 9)])
        XCTAssertTrue(reel.isLong, "Past 60 s for one game")
        XCTAssertTrue(reel.canExport, "The warning never blocks")

        let recap = session((0..<12).map { item("r\($0)", seconds: 13, start: Double($0)) }, kind: .recap)
        XCTAssertEqual(recap.lengthWarningLimit, 180)
        XCTAssertFalse(recap.isLong)
        recap.setPicked(recap.items + (0..<2).map { item("s\($0)", seconds: 13, start: 100 + Double($0)) })
        XCTAssertTrue(recap.isLong)
    }

    func testTitlesAndTheOpeningCardsStyle() throws {
        let game = session([item("x", seconds: 5, title: "Eagles vs Lakers")])
        XCTAssertEqual(game.title, "Eagles vs Lakers")
        XCTAssertFalse(game.showsLabels, "One game: no label on each clip by default")
        let shared = session([item("a", seconds: 5, tournament: "Winter Showcase"), item("b", seconds: 5, tournament: "Winter Showcase")], kind: .recap)
        XCTAssertEqual(shared.title, "Winter Showcase")
        XCTAssertTrue(shared.showsLabels, "A recap says which game each clip is from")
        let mixed = session([item("a", seconds: 5, tournament: "Winter Showcase"), item("b", seconds: 5)], kind: .recap)
        XCTAssertEqual(mixed.title, ReelSession.recapTitle)

        let organizer = EndCard.OrganizerCard(name: "Hoops League", tagline: "Est. 2001", website: "hoops.example",
                                              accent: BrandColor(red: 0.9, green: 0.4, blue: 0.1))
        let options = [EndCardOption.none, .snagPlay, EndCardOption(choice: .organizer(UUID()), title: "Hoops League", card: .organizer(organizer))]
        let reel = ReelSession(kind: .recap, items: [item("a", seconds: 5, tournament: "Winter Showcase")], endCardOptions: options,
                               endCardChoice: options[2].choice, photos: photos, sharer: CountingSharer())
        guard case .organizer(let opening)? = reel.openingCard else { return XCTFail("Expected an organizer-style title") }
        XCTAssertEqual(opening.name, "Winter Showcase")
        XCTAssertEqual(opening.tagline, "Hoops League")
        XCTAssertEqual(opening.accent, organizer.accent)
        XCTAssertNil(opening.website)
        XCTAssertFalse(opening.showsMadeWith, "\"Made with\" is left to the end card")
        reel.chooseEndCard(.none)
        guard case .organizer(let plain)? = reel.openingCard else { return XCTFail("Expected a title card") }
        XCTAssertEqual(plain.accent, BrandingCopy.snagPlayBackground)
        reel.title = "  "
        XCTAssertNil(reel.openingCard, "An empty title draws nothing")
    }

    // MARK: Real exports

    func testExportIsTheClipsPlusOpeningAndEndCards() async throws {
        let first = try await makeClipFile(seconds: 2, gray: 60, tone: true)
        let second = try await makeClipFile(seconds: 3, gray: 180, tone: true)
        let reel = session([item(first, seconds: 2, start: 0), item(second, seconds: 3, start: 10)])
        reel.format = .wide
        reel.chooseEndCard(.snagPlay)
        let withCards = try await export(reel)
        let length = try await duration(of: withCards)
        XCTAssertEqual(length, 1.5 + 2 + 3 + 1.5, accuracy: 0.1)
        XCTAssertEqual(length, reel.totalLength, accuracy: 0.1)
        // The title card is drawn (dark), then the clips, then the SnagPlay card (dark).
        let title = try await centerGray(withCards, at: 0.75)
        let firstClip = try await centerGray(withCards, at: 2.5)
        let secondClip = try await centerGray(withCards, at: 5)
        XCTAssertLessThan(title, 40)
        XCTAssertEqual(firstClip, 60, accuracy: 25)
        XCTAssertEqual(secondClip, 180, accuracy: 25)

        reel.showsTitle = false
        reel.chooseEndCard(.none)
        let plain = try await export(reel)
        let plainLength = try await duration(of: plain)
        XCTAssertEqual(plainLength, 5, accuracy: 0.1)
    }

    func testClipsPlayInTheArrangedOrder() async throws {
        let dark = try await makeClipFile(seconds: 1, gray: 40)
        let middle = try await makeClipFile(seconds: 1, gray: 128)
        let bright = try await makeClipFile(seconds: 1, gray: 220)
        let reel = session([item(dark, seconds: 1, start: 0), item(middle, seconds: 1, start: 1), item(bright, seconds: 1, start: 2)])
        reel.format = .wide
        reel.showsTitle = false
        reel.move(fromOffsets: IndexSet(integer: 2), toOffset: 0)
        let url = try await export(reel)
        let levels = [try await centerGray(url, at: 0.5), try await centerGray(url, at: 1.5), try await centerGray(url, at: 2.5)]
        XCTAssertEqual(levels[0], 220, accuracy: 25)
        XCTAssertEqual(levels[1], 40, accuracy: 25)
        XCTAssertEqual(levels[2], 128, accuracy: 25)
    }

    func testSlowMoToggleUsesTheSlowMoVersion() async throws {
        let clip = try await makeClipFile(seconds: 2, gray: 40)
        let slow = try await makeClipFile(seconds: 4, gray: 220)
        let reel = session([item(clip, seconds: 2, slowMo: (slow, 4))])
        reel.format = .wide
        reel.showsTitle = false
        XCTAssertEqual(reel.totalLength, 2, accuracy: 0.001)
        reel.setSlowMo(true, for: reel.items[0].id)
        XCTAssertEqual(reel.totalLength, 4, accuracy: 0.001)
        let url = try await export(reel)
        let length = try await duration(of: url)
        let level = try await centerGray(url, at: 3)
        XCTAssertEqual(length, 4, accuracy: 0.1)
        XCTAssertEqual(level, 220, accuracy: 25)

        // A clip without a slow-mo version ignores the toggle.
        let plain = session([item(clip, seconds: 2)])
        plain.setSlowMo(true, for: plain.items[0].id)
        XCTAssertFalse(plain.items[0].usesSlowMo)
    }

    func testDeletedClipIsSkippedWithANoticeAndTheRestSaved() async throws {
        let kept1 = try await makeClipFile(seconds: 1, gray: 60)
        let gone = try await makeClipFile(seconds: 2, gray: 120)
        let kept2 = try await makeClipFile(seconds: 1, gray: 180)
        let reel = session([item(kept1, seconds: 1, start: 0), item(gone, seconds: 2, start: 5), item(kept2, seconds: 1, start: 9)])
        reel.format = .wide
        reel.showsTitle = false
        // The clip is deleted while the reel is open: only its file goes; the reel holds no record.
        StorageManager.removeFile(at: StorageManager.clipURL(filename: gone))

        reel.save()
        await reel.finish()
        XCTAssertEqual(reel.phase, .saved)
        XCTAssertEqual(reel.skipped, ["Eagles vs Lakers · 0:05"])
        let saved = try XCTUnwrap(photos.saved.first)
        let length = try await duration(of: saved)
        XCTAssertEqual(length, 2, accuracy: 0.1)
        XCTAssertTrue(reelExportsLeft.isEmpty, "The temporary reel is removed once saved")

        // Every clip gone: a clear failure, nothing saved.
        let empty = session([item("missing-\(UUID()).mov", seconds: 3)])
        empty.save()
        await empty.finish()
        XCTAssertEqual(empty.phase, .failed(ReelError.noClips.localizedDescription))
        XCTAssertEqual(photos.saved.count, 1)
    }

    func testMusicIsTrimmedFadedAndRemovedAfterwards() async throws {
        let clip = try await makeClipFile(seconds: 4, gray: 100, tone: false)
        let song = FileManager.default.temporaryDirectory.appendingPathComponent("song-\(UUID().uuidString).mov")
        files.append(song)
        try await TestMedia.makeVideo(at: song, seconds: 10, fps: 5, gray: 0, withTone: true)

        let reel = session([item(clip, seconds: 4)])
        reel.format = .wide
        reel.showsTitle = false
        reel.importMusic(from: song)
        XCTAssertEqual(reel.sound, .music)
        let copy = StorageManager.reelMusicURL(filename: try XCTUnwrap(reel.musicFilename))
        XCTAssertTrue(StorageManager.fileExists(at: copy), "The song is the app's own copy")
        XCTAssertEqual(copy.deletingLastPathComponent().standardizedFileURL, StorageManager.reelMusicDirectory.standardizedFileURL)

        reel.save()
        await reel.finish()
        XCTAssertEqual(reel.phase, .saved)
        let saved = try XCTUnwrap(photos.saved.first)
        let asset = AVURLAsset(url: saved)
        let audio = try await asset.loadTracks(withMediaType: .audio)
        XCTAssertFalse(audio.isEmpty)
        for track in audio {
            let range = try await track.load(.timeRange)
            XCTAssertLessThanOrEqual(range.end.seconds, 4.05, "Music is cut to the reel's length")
        }
        let middle = try await TestMedia.audioLevel(of: saved, from: 1, to: 2)
        let end = try await TestMedia.audioLevel(of: saved, from: 3.85, to: 4)
        XCTAssertGreaterThan(middle, 0.02, "Music plays under the clips")
        XCTAssertLessThan(middle, 0.3, "At a low level")
        XCTAssertLessThan(end, middle * 0.35, "Faded out at the end")

        reel.close()
        XCTAssertFalse(StorageManager.fileExists(at: copy), "Removed when the reel is finished")
        XCTAssertNil(reel.musicFilename)

        // Cancelled before exporting, and switching to Clip audio only, also remove the song.
        let other = session([item(clip, seconds: 4)])
        other.importMusic(from: song)
        let otherCopy = StorageManager.reelMusicURL(filename: try XCTUnwrap(other.musicFilename))
        other.setSound(.clipAudio)
        XCTAssertFalse(StorageManager.fileExists(at: otherCopy))
        XCTAssertEqual(other.sound, .clipAudio)
    }

    func testNoSoundAndClipAudio() async throws {
        let clip = try await makeClipFile(seconds: 2, gray: 100, tone: true)
        let reel = session([item(clip, seconds: 2)])
        reel.format = .wide
        reel.showsTitle = false
        let withSound = try await export(reel)
        let level = try await TestMedia.audioLevel(of: withSound, from: 0.5, to: 1.5)
        XCTAssertGreaterThan(level, 0.1, "Clip audio only keeps the clip's sound")
        reel.setSound(.none)
        let silent = try await export(reel)
        let tracks = try await AVURLAsset(url: silent).loadTracks(withMediaType: .audio)
        XCTAssertTrue(tracks.isEmpty, "None is silent")
    }

    func testCancelLeavesNothingBehind() async throws {
        let clip = try await makeClipFile(seconds: 8, gray: 100, size: CGSize(width: 1280, height: 720), tone: true)
        let reel = session([item(clip, seconds: 8)])
        reel.format = .wide
        reel.save()
        for _ in 0..<400 {
            if reel.phase == .exporting, reel.progress > 0.02 { break }
            try await Task.sleep(for: .milliseconds(25))
        }
        XCTAssertEqual(reel.phase, .exporting)
        reel.cancel()
        await reel.finish()
        XCTAssertEqual(reel.phase, .editing)
        XCTAssertTrue(photos.saved.isEmpty)
        XCTAssertTrue(reelExportsLeft.isEmpty, "No finished or partial reel left: \(reelExportsLeft)")
    }

    func testRecapAcrossRecordedImportedAndMixedGames() async throws {
        let container = try ModelContainer(for: Game.self, GamePart.self, Mark.self, Clip.self, SuggestedMoment.self, Player.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = container.mainContext
        func game(_ source: GameSource, day: Double, team: String) -> Game {
            let game = Game(label: "", recordedAt: Date(timeIntervalSince1970: day * 86_400), videoFilename: "g-\(UUID()).mov",
                            durationSeconds: 600, source: source, videoFileSize: 1, team: team)
            game.tournament = "Winter Showcase"
            context.insert(game)
            return game
        }
        let recorded = game(.recorded, day: 3, team: "Eagles")
        let imported = game(.imported, day: 1, team: "Hawks")
        // Mixed: a recorded game with an imported second part.
        let mixed = game(.recorded, day: 2, team: "Owls")
        let secondPart = GamePart(index: 1, videoFilename: "p2-\(UUID()).mov", durationSeconds: 300, videoFileSize: 1, recordedAt: .now)
        context.insert(secondPart)
        mixed.parts.append(secondPart)
        func clip(in game: Game, part: GamePart? = nil, start: Double, gray: Int32) async throws -> Clip {
            let filename = try await makeClipFile(seconds: 1, gray: gray)
            let clip = Clip(filename: filename, startSeconds: start, endSeconds: start + 1, fileSize: 1)
            context.insert(clip)
            clip.game = game
            clip.part = part ?? game.orderedParts.first
            clipIDs.append(clip.id)
            return clip
        }
        let clips = [
            try await clip(in: recorded, start: 50, gray: 200),
            try await clip(in: mixed, part: secondPart, start: 10, gray: 120),
            try await clip(in: mixed, start: 400, gray: 90),
            try await clip(in: imported, start: 70, gray: 40),
        ]
        try context.save()

        let reel = ReelSession(kind: .recap, items: clips.map(ReelItem.init(clip:)), photos: photos, sharer: CountingSharer())
        // Game date, then part, then time; whatever the source.
        XCTAssertEqual(reel.items.map(\.clipID), [clips[3].id, clips[2].id, clips[1].id, clips[0].id])
        XCTAssertEqual(reel.title, "Winter Showcase")
        XCTAssertTrue(reel.items.allSatisfy { $0.label?.tournament == "Winter Showcase" }, "Each clip carries its game's label")
        // Only a game with several videos names the part.
        XCTAssertEqual(reel.items.map(\.position), ["1:10", "Part 1 · 6:40", "Part 2 · 0:10", "0:50"])
        reel.format = .wide
        reel.showsTitle = false
        let url = try await export(reel)
        let length = try await duration(of: url)
        XCTAssertEqual(length, 4, accuracy: 0.1)
        let levels = [try await centerGray(url, at: 0.5), try await centerGray(url, at: 1.5),
                      try await centerGray(url, at: 2.5), try await centerGray(url, at: 3.5)]
        for (level, expected) in zip(levels, [40.0, 90, 120, 200]) {
            XCTAssertEqual(level, expected, accuracy: 25)
        }
    }

    func testVerticalReelUsesSavedScansAndScansOnlyTheRest() async throws {
        let landscape = CGSize(width: 1280, height: 720)
        let cachedFile = try await makeClipFile(seconds: 2, gray: 100, size: landscape)
        let freshFile = try await makeClipFile(seconds: 2, gray: 150, size: landscape)
        let portraitFile = try await makeClipFile(seconds: 1, gray: 200, size: CGSize(width: 180, height: 320))
        let cached = item(cachedFile, seconds: 2, start: 0), fresh = item(freshFile, seconds: 2, start: 5)
        let portrait = item(portraitFile, seconds: 1, start: 9)
        // Motion sweeping left to right: auto-follow moves the frame.
        let sweep = stride(from: 0.0, through: 2.0, by: 0.25).map { MotionSample(time: $0, x: 0.15 + 0.35 * $0, y: 0.5) }
        StorageManager.saveMotionScan(sweep, forClipID: cached.clipID, source: cached.source)

        final class Calls: @unchecked Sendable {
            var urls: [URL] = []
            var phases: [ReelSession.Phase] = []
            var reel: ReelSession?
        }
        let calls = Calls()
        let reel = session([cached, fresh, portrait]) { url, _ in
            calls.urls.append(url)
            await MainActor.run { if let phase = calls.reel?.phase { calls.phases.append(phase) } }
            return sweep
        }
        calls.reel = reel
        reel.format = .tall
        let plan = try await reel.plan(for: reel.items)
        XCTAssertEqual(calls.urls, [fresh.source], "The saved scan is used; only the clip without one is scanned")
        XCTAssertEqual(calls.phases, [.findingAction(clip: 1, count: 1, progress: 0)])
        XCTAssertNotNil(StorageManager.loadMotionScan(forClipID: fresh.clipID, source: fresh.source), "The new scan is saved")
        let wide = FramingPreset.wide.zoom(videoSize: landscape)
        XCTAssertEqual(try XCTUnwrap(plan.segments[0].framing).zoom, wide, accuracy: 0.0001)
        XCTAssertNotNil(plan.segments[0].aimPath, "Follows the action from the saved scan")
        XCTAssertNotNil(plan.segments[1].aimPath)
        XCTAssertNil(plan.segments[2].framing, "Portrait clips are fitted, not framed")

        // A second export scans nothing.
        _ = try await reel.plan(for: reel.items)
        XCTAssertEqual(calls.urls.count, 1)

        let url = FileManager.default.temporaryDirectory.appendingPathComponent("reel-tall-\(UUID().uuidString).mov")
        files.append(url)
        try await ClipExtractor.exportReel(plan, to: url) { _ in }
        let tracks = try await AVURLAsset(url: url).loadTracks(withMediaType: .video)
        let track = try XCTUnwrap(tracks.first)
        let size = try await track.load(.naturalSize)
        XCTAssertEqual(size, CGSize(width: 1080, height: 1920))
        let length = try await duration(of: url)
        XCTAssertEqual(length, 1.5 + 2 + 2 + 1, accuracy: 0.1)
    }

    /// Gray levels on a 5×5 grid across the frame at `seconds`, as shown (rotation applied).
    private func grayGrid(_ url: URL, at seconds: Double) async throws -> [Double] {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        let image = try await generator.image(at: CMTime(seconds: seconds, preferredTimescale: 600)).image
        let (width, height) = (image.width, image.height)
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let context = CGContext(data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let steps = [0.1, 0.3, 0.5, 0.7, 0.9]
        return steps.flatMap { fy in
            steps.map { fx in
                let offset = (Int(Double(height) * fy) * width + Int(Double(width) * fx)) * 4
                return (Double(pixels[offset]) + Double(pixels[offset + 1]) + Double(pixels[offset + 2])) / 3
            }
        }
    }

    /// Phones store a rotation with each video; a reel turns each clip upright by its own, so a
    /// rotated clip looks the same in the reel as in Photos.
    func testRotatedClipsAreUprightInTheReel() async throws {
        let stored = CGSize(width: 320, height: 180)
        let cases: [(CGAffineTransform, ReelFormat)] = [
            // Filmed upright (portrait): fills a 9:16 reel.
            (CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: stored.height, ty: 0), .tall),
            // Upside down (landscape the other way): fills a 16:9 reel.
            (CGAffineTransform(a: -1, b: 0, c: 0, d: -1, tx: stored.width, ty: stored.height), .wide),
        ]
        for (transform, format) in cases {
            let banded = FileManager.default.temporaryDirectory.appendingPathComponent("banded-\(UUID().uuidString).mov")
            files.append(banded)
            try await BandedVideo.make(at: banded, size: stored, seconds: 1, fps: 10)
            let source = AVURLAsset(url: banded)
            let track = try await source.loadTracks(withMediaType: .video)[0]
            let composition = AVMutableComposition()
            let rotated = try XCTUnwrap(composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid))
            try rotated.insertTimeRange(try await track.load(.timeRange), of: track, at: .zero)
            rotated.preferredTransform = transform
            let filename = "reeltest-\(UUID().uuidString).mov"
            let clipURL = StorageManager.clipURL(filename: filename)
            files.append(clipURL)
            let remux = try XCTUnwrap(AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetPassthrough))
            remux.outputURL = clipURL
            remux.outputFileType = .mov
            await remux.export()
            XCTAssertNil(remux.error)

            let reel = session([item(filename, seconds: 1)])
            reel.format = format
            reel.showsTitle = false
            let url = try await export(reel)
            let expected = try await grayGrid(clipURL, at: 0.5)
            let actual = try await grayGrid(url, at: 0.5)
            for (index, (want, got)) in zip(expected, actual).enumerated() {
                XCTAssertEqual(got, want, accuracy: 20, "\(format) grid point \(index)")
            }
        }
    }

    func testDeletingAClipLeavesAnOpenReelAlone() async throws {
        let container = try ModelContainer(for: Game.self, GamePart.self, Mark.self, Clip.self, SuggestedMoment.self, Player.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = container.mainContext
        let game = Game(label: "", recordedAt: .now, videoFilename: "g-\(UUID()).mov", durationSeconds: 600, source: .imported, videoFileSize: 1)
        context.insert(game)
        let filename = try await makeClipFile(seconds: 1, gray: 100)
        let clip = Clip(filename: filename, startSeconds: 0, endSeconds: 1, fileSize: 1)
        context.insert(clip)
        clip.game = game
        try context.save()
        let reel = ReelSession(kind: .game, items: [ReelItem(clip: clip)], photos: photos, sharer: CountingSharer())
        StorageManager.deleteClip(clip, in: context)
        XCTAssertEqual(reel.items.count, 1, "The reel keeps its own copy of the details")
        XCTAssertFalse(reel.items[0].isOnPhone)
        XCTAssertEqual(reel.totalLength, 1 + 1.5, accuracy: 0.001)
    }
}
