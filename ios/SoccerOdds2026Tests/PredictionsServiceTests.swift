import XCTest
@testable import SoccerOdds2026

@MainActor
final class PredictionsServiceTests: XCTestCase {
    private func fixtureData() throws -> Data {
        let url = Bundle(for: Self.self).url(forResource: "sample-predictions", withExtension: "json")!
        return try Data(contentsOf: url)
    }

    func testDecodeStaticHelperParsesMatches() throws {
        let file = try PredictionsService.decode(fixtureData())
        XCTAssertEqual(file.matches.count, 1)
        XCTAssertEqual(file.matches.first?.teams.away, "Poland")
    }

    func testInvalidOrIncompleteArchiveNeverBecomesALiveFeed() throws {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "tournament-2026", withExtension: "json"))
        let data = try Data(contentsOf: url)
        XCTAssertNotNil(TournamentArchive.load(data))
        XCTAssertNil(TournamentArchive.load(Data("{}".utf8)))
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object["history"] = [String: Any]()
        XCTAssertNil(TournamentArchive.load(try JSONSerialization.data(withJSONObject: object)))
    }

    func testApplyingDataPopulatesPublishedMatches() throws {
        let service = PredictionsService()
        try service.apply(fixtureData())
        XCTAssertEqual(service.matches.count, 1)
    }

    func testBundledArchiveSurvivesRefreshAndKeepsPregameValues() async throws {
        let archive = try XCTUnwrap(TournamentArchive.bundled)
        let service = PredictionsService(archive: archive.predictions)
        let simulation = SimulationService(archive: archive.simulation)
        let history = OddsHistoryService(archive: archive.history)
        let scorecard = TrackRecordService(archive: archive.trackRecord)
        XCTAssertEqual(service.matches.count, 104)
        XCTAssertEqual(service.matches.filter(\.isCloseMatch).count, 4)
        XCTAssertTrue(service.matches.allSatisfy { $0.regulation != nil })
        let first = try XCTUnwrap(service.matches.first)
        await service.refresh()
        await simulation.refresh()
        await history.refresh()
        await scorecard.refresh()
        XCTAssertEqual(service.matches, archive.predictions.matches)
        XCTAssertEqual(simulation.simulation?.teams.count, 48)
        XCTAssertEqual(simulation.simulation?.generatedAt, archive.simulation.generatedAt)
        XCTAssertEqual(history.snapshots(for: first.id).last?.home, first.probs1x2.home)
        XCTAssertNotNil(first.sampleDate)
        XCTAssertEqual(scorecard.trackRecord?.settledMatches, 104)
        XCTAssertEqual(scorecard.trackRecord?.byMarket["1x2"]?.hitRate, 0.615)
        XCTAssertNil(scorecard.loadError)
        XCTAssertNil(service.loadError)
        XCTAssertNil(simulation.loadError)
        XCTAssertNil(history.loadError)
    }
}
