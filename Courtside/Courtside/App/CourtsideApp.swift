import SwiftData
import SwiftUI

@main
struct CourtsideApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    private let container: ModelContainer

    init() {
        // Before any file is written: the Mac build only ever stores inside its sandbox (decision 0040).
        guard Platform.hasPrivateStorage else {
            fatalError("SnagPlay for Mac must run in its App Sandbox; build it with CourtsideMac.entitlements.")
        }
        // A Mac test run starts from an empty library of its own, never the real one.
        if let root = StorageManager.testLibraryRoot { try? FileManager.default.removeItem(at: root) }
        StorageManager.prepareDirectories()
        let configuration = AppEnvironment.libraryConfiguration
        // Before the parts schema first opens the store (decision 0022).
        if !configuration.isStoredInMemoryOnly {
            StorageManager.backUpStoreBeforeParts(storeURL: configuration.url)
        }
        do {
            container = try ModelContainer(for: Game.self, GamePart.self, Mark.self, Clip.self, SuggestedMoment.self, Player.self,
                                           Organizer.self, configurations: configuration)
        } catch {
            fatalError("Could not open the game database: \(error)")
        }
        // Games from before parts get their Part 1 before anything reads parts.
        StorageManager.migrateToParts(in: container.mainContext)
        // Unit tests run inside this app and create and delete their own files in Documents;
        // launch maintenance mustn't race them (it would "recover" test videos as games).
        guard !AppEnvironment.isUnitTesting else { return }
        StorageManager.performLaunchCleanup(in: container.mainContext)
        StorageManager.removeUnusedOrganizerLogos(in: container.mainContext)
        let context = container.mainContext
        Task { await StorageManager.recoverRecordings(in: context) }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .macWindowSizing()
        }
        .modelContainer(container)
        .commands { MacCommands() }
    }
}

enum AppEnvironment {
    /// Unit tests run hosted inside the app, sharing its files and settings.
    static let isUnitTesting = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil

    /// Mac test runs use their own files and an in-memory store, never the founder's library (decision 0040).
    static var usesTestLibrary: Bool { isUnitTesting && Platform.isMac }

    /// The game database the app opens: the real one, or (Mac test runs) one held in memory.
    static var libraryConfiguration: ModelConfiguration {
        usesTestLibrary ? ModelConfiguration(isStoredInMemoryOnly: true) : ModelConfiguration()
    }
}
