import SwiftUI

@main
struct SoccerOdds2026App: App {
    private var hostingUnitTests: Bool {
        #if DEBUG
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        #else
        false
        #endif
    }

    var body: some Scene {
        WindowGroup {
            if hostingUnitTests {
                // Each StoreKit test owns its transaction observer and local session.
                Color.clear
            } else if let archive = TournamentArchive.bundled {
                ArchiveRoot(archive: archive)
            } else {
                ContentUnavailableView("Match data unavailable", systemImage: "externaldrive.badge.exclamationmark",
                                       description: Text("The 2026 tournament has ended. Try reopening the archive."))
            }
        }
    }
}

// Only construct the services, paywall and ad components with a validated archive.
private struct ArchiveRoot: View {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var service: PredictionsService
    @StateObject private var favorites = FavoriteStore()
    @State private var consent = ConsentManager()
    @State private var gate = AdGate()
    @State private var interstitial = InterstitialAdManager()
    @State private var proStore = ProStore()
    @State private var simService: SimulationService
    @State private var trackService: TrackRecordService
    @State private var oddsHistory: OddsHistoryService

    init(archive: TournamentArchive) {
        _service = StateObject(wrappedValue: PredictionsService(archive: archive.predictions))
        _simService = State(initialValue: SimulationService(archive: archive.simulation))
        _trackService = State(initialValue: TrackRecordService(archive: archive.trackRecord))
        _oddsHistory = State(initialValue: OddsHistoryService(archive: archive.history))
    }

    var body: some View {
        RootView()
            // Die Palette ist fest dunkel (Theme.depthBase #0f1419), die
            // Oberflaeche benutzt aber an 36 Stellen .primary und .secondary.
            // Ohne dieses Pinning stehen sie im hellen Systemmodus fast
            // schwarz auf fast schwarz.
            .preferredColorScheme(.dark)
            .environmentObject(service)
            .environmentObject(favorites)
            .environment(consent)
            .environment(gate)
            .environment(interstitial)
            .environment(proStore)
            .environment(simService)
            .environment(trackService)
            .environment(oddsHistory)
            .task {
                #if DEBUG
                if ProcessInfo.processInfo.arguments.contains("-screenshotData") {
                    consent.bootstrapForScreenshots()
                    return
                }
                #endif
                await proStore.refreshEntitlements()
            }
            // A free launch may finish its store lookup during a manual privacy check.
            .onChange(of: proStore.hasSettledFreeAccess && !consent.checkingPrivacyOptions
                      && scenePhase == .active, initial: true) { _, eligible in
                guard eligible else { return }
                Task { await consent.bootstrap(for: proStore) }
            }
            .onChange(of: consent.canRequestAds, initial: true) { _, _ in
                interstitial.updatePermission(consent)
            }
            .task { await simService.refresh() }
            .task { await oddsHistory.refresh() }
    }
}
