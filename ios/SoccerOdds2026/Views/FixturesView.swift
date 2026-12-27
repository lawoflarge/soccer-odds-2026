import SwiftUI

struct FixturesView: View {
    @EnvironmentObject var service: PredictionsService
    @EnvironmentObject var favorites: FavoriteStore
    @Environment(ConsentManager.self) private var consent
    @Environment(ProStore.self) private var store
    @State private var filter: Filter = .all
    @State private var path: [Match] = []

    enum Filter: CaseIterable, Hashable {
        case all, close, myTeam

        var title: String {
            switch self {
            case .all: String(localized: "All")
            case .close: String(localized: "Close matchups")
            case .myTeam: String(localized: "My Team")
            }
        }
    }

    private static var isScreenshotMode: Bool {
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains("-screenshotData")
        #else
        return false
        #endif
    }

    private var filtered: [Match] {
        service.matches.filter { m in
            switch filter {
            case .all: return true
            case .close: return m.isCloseMatch
            case .myTeam:
                guard let t = favorites.favoriteTeam else { return false }
                return m.teams.home == t || m.teams.away == t
            }
        }
    }

    private var grouped: [(String, [Match])] {
        let fmt = DateFormatter()
        fmt.setLocalizedDateFormatFromTemplate("EEE d MMM y")
        let groups = Dictionary(grouping: filtered) { (m: Match) -> String in
            guard let d = m.kickoffDate else { return String(localized: "TBD") }
            return fmt.string(from: d)
        }
        return groups.sorted { ($0.value.first?.kickoff ?? "") < ($1.value.first?.kickoff ?? "") }
    }

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if service.matches.isEmpty {
                    ContentUnavailableView(
                        "Match data unavailable",
                        systemImage: "soccerball",
                        description: Text("The 2026 tournament has ended. Try reopening the archive.")
                    )
                } else if filtered.isEmpty {
                    if filter == .myTeam {
                        ContentUnavailableView(
                            "No matches for this team",
                            systemImage: "star",
                            description: Text("Choose a team in My Team to see its games here.")
                        )
                    } else {
                        ContentUnavailableView("No close matchups", systemImage: "soccerball")
                    }
                } else {
                    List {
                        if service.isArchive {
                            VStack(alignment: .leading, spacing: Theme.s2) {
                                Label("Pregame forecasts", systemImage: "clock.arrow.circlepath")
                                    .font(.headline)
                                if filter == .close {
                                    Text("The two teams’ win probabilities were less than five percentage points apart.")
                                } else {
                                    Text("Pick a forecast saved before scheduled kickoff. Open the match to reveal the score after 90 minutes.")
                                }
                            }
                            .font(.subheadline)
                            .listRowBackground(Color.clear)
                        }
                        ForEach(grouped, id: \.0) { day, matches in
                            Section(day) {
                                ForEach(matches) { m in
                                    NavigationLink(value: m) { MatchRow(match: m) }
                                        .listRowSeparator(.hidden)
                                        .listRowInsets(EdgeInsets(top: Theme.s1, leading: Theme.s4, bottom: Theme.s1, trailing: Theme.s4))
                                        .listRowBackground(Color.clear)
                                }
                            }
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                    .background(Color(.systemGroupedBackground))
                }
            }
            .navigationTitle("Soccer Odds 2026")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Picker("Filter", selection: $filter) {
                        ForEach(Filter.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                }
            }
            .navigationDestination(for: Match.self) { MatchDetailView(match: $0) }
            .safeAreaInset(edge: .bottom) {
                if store.hasSettledFreeAccess && consent.canRequestAds && !Self.isScreenshotMode {
                    AdBannerView().frame(height: 50)
                }
            }
        }
        .task {
            await service.refresh()
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-openFirst"), let first = service.matches.first {
                path = [first]
            }
            #endif
        }
    }
}
