import SwiftData
import UIKit
import XCTest
@testable import Courtside

/// Organizers (decision 0037): the model and its migration, logo copies and their cleanup, the
/// editor, and the remembered end card.
@MainActor
final class OrganizerTests: XCTestCase {
    private var container: ModelContainer!
    private var logos: [String] = []

    override func setUp() async throws {
        StorageManager.prepareDirectories()
        container = try ModelContainer(for: Game.self, GamePart.self, Mark.self, Clip.self, SuggestedMoment.self, Player.self,
                                       Organizer.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    }

    override func tearDown() async throws {
        // Every logo a test made, whether or not the code under test removed it.
        logos.forEach(StorageManager.removeOrganizerLogo(filename:))
        container = nil
    }

    /// A small PNG with a transparent corner, as a picked logo would be.
    private func logoData(size: CGSize = CGSize(width: 300, height: 120)) -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).pngData { context in
            UIColor.blue.setFill()
            context.fill(CGRect(x: 0, y: 0, width: size.width / 2, height: size.height))
        }
    }

    private func savedLogo() throws -> String {
        let filename = try StorageManager.saveOrganizerLogo(logoData())
        logos.append(filename)
        return filename
    }

    private func exists(_ filename: String) -> Bool {
        StorageManager.fileExists(at: StorageManager.organizerLogoURL(filename: filename))
    }

    // MARK: Logo copies

    func testLogoIsCopiedAsAPNGInTheOrganizersFolderByRelativeName() throws {
        let filename = try savedLogo()
        XCTAssertFalse(filename.contains("/"), "only a file name is stored")
        XCTAssertTrue(filename.hasSuffix(".png"))
        let url = StorageManager.organizerLogoURL(filename: filename)
        XCTAssertEqual(url.deletingLastPathComponent().lastPathComponent, "Organizers")
        XCTAssertTrue(exists(filename))
        XCTAssertFalse(StorageManager.fileExists(at: StorageManager.partialURL(for: url)), "no partial file left")
        let image = try XCTUnwrap(UIImage(contentsOfFile: url.path))
        XCTAssertEqual(image.size.width * image.scale, 300, accuracy: 1)
    }

    func testBigLogosAreScaledDownAndNonImagesAreRefused() throws {
        let filename = try StorageManager.saveOrganizerLogo(logoData(size: CGSize(width: 2400, height: 600)))
        logos.append(filename)
        let image = try XCTUnwrap(UIImage(contentsOfFile: StorageManager.organizerLogoURL(filename: filename).path))
        XCTAssertLessThanOrEqual(max(image.size.width, image.size.height) * image.scale, CGFloat(StorageManager.organizerLogoMaxPixels))
        XCTAssertThrowsError(try StorageManager.saveOrganizerLogo(Data("not a picture".utf8)))
    }

    // MARK: Delete cleanup

    func testDeletingAnOrganizerRemovesItsLogoAndNothingElse() throws {
        let context = container.mainContext
        let kept = try savedLogo()
        let doomed = try savedLogo()
        let keep = Organizer(name: "Hoops League", logoFilename: kept)
        let remove = Organizer(name: "Summer Jam", tagline: "Since 2010", website: "summerjam.org", logoFilename: doomed)
        context.insert(keep)
        context.insert(remove)
        try context.save()

        StorageManager.deleteOrganizer(remove, in: context)

        XCTAssertEqual(Organizer.all(in: context).map(\.name), ["Hoops League"])
        XCTAssertFalse(exists(doomed), "its logo is gone")
        XCTAssertTrue(exists(kept), "another organizer's logo stays")
    }

    func testDeletingAnOrganizerWithoutALogoWorks() throws {
        let context = container.mainContext
        let organizer = Organizer(name: "No Logo Cup")
        context.insert(organizer)
        try context.save()
        StorageManager.deleteOrganizer(organizer, in: context)
        XCTAssertTrue(Organizer.all(in: context).isEmpty)
    }

    func testLaunchSweepRemovesOnlyLogosNoOrganizerUses() throws {
        let context = container.mainContext
        let folder = FileManager.default.temporaryDirectory.appending(path: "organizers-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try logoData().write(to: folder.appending(path: "logo-used.png"))
        try logoData().write(to: folder.appending(path: "logo-stray.png"))
        context.insert(Organizer(name: "Hoops League", logoFilename: "logo-used.png"))
        try context.save()

        StorageManager.removeUnusedOrganizerLogos(in: context, directory: folder)

        let left = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        XCTAssertEqual(left, ["logo-used.png"])
    }

    // MARK: Editor

    func testCancellingAnEditRemovesLogosPickedDuringIt() throws {
        let context = container.mainContext
        let original = try savedLogo()
        let organizer = Organizer(name: "Hoops League", logoFilename: original)
        context.insert(organizer)
        try context.save()

        let editor = OrganizerEditor(organizer: organizer)
        editor.useLogo(data: logoData())
        let first = try XCTUnwrap(editor.logoFilename)
        editor.useLogo(data: logoData())
        let second = try XCTUnwrap(editor.logoFilename)
        logos += [first, second]
        XCTAssertFalse(exists(first), "a logo replaced during the edit is removed at once")
        XCTAssertTrue(exists(second))
        editor.name = "Renamed"

        editor.cancel()

        XCTAssertFalse(exists(second), "Cancel removes the logo picked during the edit")
        XCTAssertTrue(exists(original), "the organizer's own logo stays")
        XCTAssertEqual(organizer.logoFilename, original)
        XCTAssertEqual(organizer.name, "Hoops League", "nothing is saved")
    }

    func testSavingANewLogoRemovesTheOldOne() throws {
        let context = container.mainContext
        let original = try savedLogo()
        let organizer = Organizer(name: "Hoops League", logoFilename: original)
        context.insert(organizer)
        try context.save()

        let editor = OrganizerEditor(organizer: organizer)
        editor.useLogo(data: logoData())
        let replacement = try XCTUnwrap(editor.logoFilename)
        logos.append(replacement)
        editor.tagline = "  Play hard  "
        editor.website = " "
        editor.accent = BrandColor(hex: "1E3A8A")!
        XCTAssertTrue(editor.save(in: context))

        XCTAssertEqual(organizer.logoFilename, replacement)
        XCTAssertFalse(exists(original), "the replaced logo is removed")
        XCTAssertTrue(exists(replacement))
        XCTAssertEqual(organizer.tagline, "Play hard")
        XCTAssertNil(organizer.website, "a blank website is none")
        XCTAssertEqual(organizer.accentHex, "1E3A8A")
    }

    func testRemovingTheLogoAndSavingRemovesTheFile() throws {
        let context = container.mainContext
        let original = try savedLogo()
        let organizer = Organizer(name: "Hoops League", logoFilename: original)
        context.insert(organizer)
        try context.save()

        let editor = OrganizerEditor(organizer: organizer)
        editor.removeLogo()
        XCTAssertTrue(exists(original), "kept until Save, so Cancel can undo it")
        editor.save(in: context)
        XCTAssertNil(organizer.logoFilename)
        XCTAssertFalse(exists(original))
    }

    func testAddingNeedsANameAndInsertsOnSave() throws {
        let context = container.mainContext
        let editor = OrganizerEditor()
        XCTAssertTrue(editor.isAdding)
        XCTAssertFalse(editor.canSave)
        XCTAssertFalse(editor.save(in: context))
        editor.name = "  Fall Classic "
        XCTAssertTrue(editor.save(in: context))
        XCTAssertEqual(Organizer.all(in: context).map(\.name), ["Fall Classic"])
        XCTAssertEqual(Organizer.all(in: context).first?.accent, .snagPlay, "starts on the app's orange")
    }

    func testAPickedFileThatIsNotAnImageShowsAnError() throws {
        let editor = OrganizerEditor()
        editor.useLogo(data: Data("nope".utf8))
        XCTAssertNil(editor.logoFilename)
        XCTAssertNotNil(editor.logoError)
    }

    // MARK: Migration

    func testStoreFromBeforeOrganizersOpensWithItsDataAndNoOrganizers() throws {
        let storeURL = FileManager.default.temporaryDirectory.appendingPathComponent("organizers-migrate-\(UUID().uuidString).store")
        defer {
            for suffix in ["", "-shm", "-wal"] { try? FileManager.default.removeItem(at: URL(fileURLWithPath: storeURL.path + suffix)) }
        }
        let gameID = UUID()
        do {
            // The schema as shipped before organizers: every model but `Organizer`.
            let old = try ModelContainer(for: Game.self, GamePart.self, Mark.self, Clip.self, SuggestedMoment.self, Player.self,
                                         configurations: ModelConfiguration(url: storeURL))
            let context = old.mainContext
            let game = Game(id: gameID, label: "Old game", recordedAt: .now, videoFilename: "old.mov", durationSeconds: 600,
                            source: .imported, videoFileSize: 1)
            game.opponent = "Hawks"
            game.tournament = "Fall Classic"
            context.insert(game)
            // The game comes with its Part 1.
            let part = try XCTUnwrap(game.parts.first)
            let mark = Mark(offsetSeconds: 100)
            context.insert(mark)
            mark.game = game
            mark.part = part
            let clip = Clip(filename: "old-clip.mov", startSeconds: 90, endSeconds: 103, fileSize: 1, markSeconds: 100)
            context.insert(clip)
            clip.game = game
            clip.part = part
            let sam = Player(name: "Sam", number: "7")
            context.insert(sam)
            clip.player = sam
            try context.save()
        }

        do {
            // Today's app: lightweight migration adds the Organizer model.
            let container = try ModelContainer(for: Game.self, GamePart.self, Mark.self, Clip.self, SuggestedMoment.self, Player.self,
                                               Organizer.self, configurations: ModelConfiguration(url: storeURL))
            let context = container.mainContext
            let game = try XCTUnwrap(try context.fetch(FetchDescriptor<Game>()).first { $0.id == gameID })
            XCTAssertEqual(game.opponent, "Hawks")
            XCTAssertEqual(game.tournament, "Fall Classic")
            XCTAssertEqual(game.parts.count, 1)
            XCTAssertEqual(game.marks.count, 1)
            XCTAssertEqual(game.clips.first?.player?.name, "Sam")
            XCTAssertTrue(Organizer.all(in: context).isEmpty)
            context.insert(Organizer(name: "Hoops League", tagline: "Play hard"))
            try context.save()
        }

        let reopened = try ModelContainer(for: Game.self, GamePart.self, Mark.self, Clip.self, SuggestedMoment.self, Player.self,
                                          Organizer.self, configurations: ModelConfiguration(url: storeURL))
        XCTAssertEqual(Organizer.all(in: reopened.mainContext).map(\.tagline), ["Play hard"])
        XCTAssertEqual(try reopened.mainContext.fetchCount(FetchDescriptor<Clip>()), 1)
    }

    // MARK: Choice and settings

    func testEndCardChoiceIsRememberedAndADeletedOrganizerFallsBackToNone() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "organizer-tests-\(UUID().uuidString)"))
        XCTAssertEqual(BrandingSettings.lastEndCard(defaults: defaults), EndCardChoice.none, "None by default")
        XCTAssertTrue(BrandingSettings.showsWatermark(defaults: defaults), "the mark is on by default")
        defaults.set(false, forKey: BrandingSettings.watermarkKey)
        XCTAssertFalse(BrandingSettings.showsWatermark(defaults: defaults))

        let context = container.mainContext
        let league = Organizer(name: "Hoops League")
        context.insert(league)
        try context.save()
        BrandingSettings.rememberEndCard(.organizer(league.id), defaults: defaults)
        var options = EndCardOption.all(organizers: Organizer.all(in: context))
        XCTAssertEqual(options.map(\.title), ["None", AppInfo.name, "Hoops League"])
        XCTAssertEqual(EndCardOption.resolve(BrandingSettings.lastEndCard(defaults: defaults), in: options).title, "Hoops League")

        StorageManager.deleteOrganizer(league, in: context)
        options = EndCardOption.all(organizers: Organizer.all(in: context))
        XCTAssertEqual(EndCardOption.resolve(BrandingSettings.lastEndCard(defaults: defaults), in: options).choice, EndCardChoice.none)
        for choice in [EndCardChoice.none, .snagPlay, .organizer(UUID())] {
            XCTAssertEqual(EndCardChoice(rawValue: choice.rawValue), choice)
        }
    }

    func testExportSessionRemembersThePickAndUsesItsCard() {
        var remembered: [EndCardChoice] = []
        let organizer = EndCard.OrganizerCard(name: "Hoops League", accent: .snagPlay)
        let id = UUID()
        let options = [EndCardOption.none, .snagPlay, EndCardOption(choice: .organizer(id), title: "Hoops League", card: .organizer(organizer))]
        let session = ClipExportSession(
            clipID: UUID(), source: URL(fileURLWithPath: "/tmp/clip.mov"), endCardOptions: options,
            endCardChoice: .organizer(UUID()), rememberEndCard: { remembered.append($0) }
        )
        XCTAssertEqual(session.endCardChoice, EndCardChoice.none, "a stored pick for a deleted organizer starts at None")
        XCTAssertNil(session.endCard)
        session.chooseEndCard(.organizer(id))
        XCTAssertEqual(session.endCard, .organizer(organizer))
        XCTAssertEqual(session.plan(for: .original).endCard, .organizer(organizer))
        XCTAssertEqual(session.additions, ["end card"])
        XCTAssertEqual(remembered, [.organizer(id)])
    }

    func testColorsAndWording() {
        XCTAssertEqual(BrandColor(hex: "#F06B21")?.hex, "F06B21")
        XCTAssertNil(BrandColor(hex: "zz"))
        XCTAssertEqual(BrandColor(UIColor(red: 1, green: 0, blue: 0, alpha: 1)).hex, "FF0000")
        XCTAssertTrue(BrandColor(hex: "FFFFFF")!.isLight)
        XCTAssertFalse(BrandColor(hex: "1E3A8A")!.isLight)
        XCTAssertEqual(BrandingCopy.list(["label"]), "label")
        XCTAssertEqual(BrandingCopy.list(["label", "mark"]), "label and mark")
        XCTAssertEqual(BrandingCopy.list(["label", "mark", "end card"]), "label, mark and end card")
        XCTAssertEqual(BrandingCopy.watermark, AppInfo.name)
    }
}
