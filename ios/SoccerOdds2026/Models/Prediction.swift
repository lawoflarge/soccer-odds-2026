import Foundation

/// Team identifiers stay stable in favorites, fixture lookups and the archive.
enum TeamName {
    static func display(_ id: String, bundle: Bundle = .main) -> String {
        bundle.localizedString(forKey: id, value: id, table: "Teams")
    }
}

/// A pregame archive for the completed tournament. It must stay separate from the live cache.
struct TournamentArchive: Decodable {
    let predictions: PredictionsFile
    let simulation: TournamentSimulation
    let history: OddsHistory
    let trackRecord: TrackRecord

    enum CodingKeys: String, CodingKey {
        case predictions, simulation, history
        case trackRecord = "track_record"
    }

    static let bundled: TournamentArchive? = {
        guard let url = Bundle.main.url(forResource: "tournament-2026", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return load(data)
    }()

    static func load(_ data: Data) -> TournamentArchive? {
        guard let archive = try? JSONDecoder().decode(Self.self, from: data) else { return nil }
        let games = archive.predictions.matches
        guard games.count == 104, archive.predictions.count == games.count,
              archive.history.count == games.count, Set(games.map(\.id)) == Set(archive.history.keys),
              games.allSatisfy({ $0.regulation != nil && $0.sampleDate != nil && archive.history[$0.id]?.isEmpty == false }),
              archive.simulation.teams.count == 48, archive.trackRecord.settledMatches == games.count else { return nil }
        return archive
    }
}

struct PredictionsFile: Codable {
    let updated: String
    let count: Int
    let matches: [Match]
}

struct Match: Codable, Identifiable, Hashable {
    let id: String
    let teams: Teams
    let kickoff: String          // ISO 8601 UTC
    let sampledAt: String?
    let regulation: RegulationScore?
    let probs1x2: Probs1x2
    let topScores: [ScoreProb]
    let goalMarkets: GoalMarkets
    // Optional Pro-fields — absent in legacy JSON, decoded as nil without error.
    let phase: String?
    let group: String?
    let xg: XG?
    let marketsExt: MarketsExt?
    let edge: MatchEdge?

    enum CodingKeys: String, CodingKey {
        case id, teams, kickoff, regulation
        case sampledAt = "sampled_at"
        case probs1x2 = "probs_1x2"
        case topScores = "top_scores"
        case goalMarkets = "goal_markets"
        case phase, group, xg
        case marketsExt = "markets_ext"
        case edge
    }

    var kickoffDate: Date? { ISO8601DateFormatter().date(from: kickoff) }

    var sampleDate: Date? {
        guard let sampledAt else { return nil }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: sampledAt)
    }

    /// The published estimates are rounded to tenths of a percentage point.
    var isCloseMatch: Bool {
        abs((probs1x2.home * 10).rounded() - (probs1x2.away * 10).rounded()) < 50
    }
}

struct RegulationScore: Codable, Hashable {
    let home: Int
    let away: Int
}

struct Teams: Codable, Hashable {
    let home: String
    let away: String
}

struct Probs1x2: Codable, Hashable {
    let home: Double
    let draw: Double
    let away: Double
}

struct ScoreProb: Codable, Identifiable, Hashable {
    let score: String
    let pct: Double
    var id: String { score }
}

struct GoalMarkets: Codable, Hashable {
    let overUnder2_5: Double
    let btts: Double

    enum CodingKeys: String, CodingKey {
        case overUnder2_5 = "over_under_2_5"
        case btts
    }
}

struct XG: Codable, Hashable {
    let home: Double
    let away: Double
}

struct MarketsExt: Codable, Hashable {
    let over15: Double
    let over35: Double
    let correctScore: [ScoreProb]

    enum CodingKeys: String, CodingKey {
        case over15 = "over_1_5"
        case over35 = "over_3_5"
        case correctScore = "correct_score"
    }
}

struct MatchEdge: Codable, Hashable {
    let side: String
    let valuePct: Double

    enum CodingKeys: String, CodingKey {
        case side
        case valuePct = "value_pct"
    }
}
