import XCTest
@testable import SoccerOdds2026

final class LocalizationTests: XCTestCase {
    private let languages = [
        "ar", "bn", "ca", "cs", "da", "de", "el", "en", "es", "es-MX", "fi", "fr",
        "fr-CA", "gu", "he", "hi", "hr", "hu", "id", "it", "ja", "kn", "ko", "ml",
        "mr", "ms", "nb", "nl", "or", "pa", "pl", "pt-BR", "pt-PT", "ro", "ru", "sk",
        "sl", "sv", "ta", "te", "th", "tr", "uk", "ur", "vi", "zh-Hans", "zh-Hant",
    ]

    private func bundle(_ language: String) throws -> Bundle {
        let url = try XCTUnwrap(Bundle(for: PredictionsService.self).resourceURL)
        return try XCTUnwrap(Bundle(url: url.appendingPathComponent("\(language).lproj")))
    }

    func testEveryCompiledLanguageAndFormatArgument() throws {
        let matcher = try NSRegularExpression(pattern: "%(?:lld|@)")
        func arguments(_ value: String) -> [String] {
            let template = value.replacingOccurrences(of: "%%", with: "")
            let text = template as NSString
            return matcher.matches(in: template, range: NSRange(location: 0, length: text.length))
                .map { text.substring(with: $0.range) }
        }
        func read(_ table: String, _ language: String) throws -> [String: String] {
            let url = try XCTUnwrap(try bundle(language).url(forResource: table, withExtension: "strings"))
            return try PropertyListDecoder().decode([String: String].self, from: Data(contentsOf: url))
        }
        for table in ["Localizable", "CrossPromotion", "InfoPlist", "Teams"] {
            let source = try read(table, "en")
            for language in languages {
                let values = try read(table, language)
                XCTAssertEqual(Set(values.keys), Set(source.keys), "\(language) \(table)")
                for (key, original) in source {
                    let value = try XCTUnwrap(values[key])
                    XCTAssertFalse(value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    XCTAssertEqual(arguments(original), arguments(value), "\(language) \(key)")
                    XCTAssertEqual(original.components(separatedBy: "%%").count,
                                   value.components(separatedBy: "%%").count, "\(language) \(key)")
                }
            }
        }
    }

    func testTeamLabelsNeverChangeTheIdentityOfFavorites() throws {
        let matches = try XCTUnwrap(TournamentArchive.bundled?.predictions.matches)
        let teams = Set(matches.flatMap { [$0.teams.home, $0.teams.away] })
        XCTAssertEqual(teams.count, 48)
        for language in languages {
            let localized = try bundle(language)
            let labels = teams.map { TeamName.display($0, bundle: localized) }
            XCTAssertEqual(Set(labels).count, 48, language)
            XCTAssertEqual(TeamName.display("Unknown team", bundle: localized), "Unknown team")
        }
        XCTAssertEqual(TeamName.display("Germany", bundle: try bundle("de")), "Deutschland")
        XCTAssertEqual(TeamName.display("Japan", bundle: try bundle("ja")), "日本")
        XCTAssertTrue(teams.contains("Germany"))
    }

    func testDecimalProbabilitiesFollowTheSelectedRegion() {
        XCTAssertEqual(Pct.percent(0.3, digits: 1, locale: Locale(identifier: "en_US")), "0.3%")
        XCTAssertEqual(Pct.percent(12.5, digits: 1, locale: Locale(identifier: "en_US")), "12.5%")
        XCTAssertTrue(Pct.percent(12.5, digits: 1, locale: Locale(identifier: "de_DE")).contains("12,5"))
        XCTAssertEqual(Pct.percent(0, locale: Locale(identifier: "en_US")), "0%")
        XCTAssertEqual(Pct.percent(100, locale: Locale(identifier: "en_US")), "100%")
    }

    func testTurkishPercentPrecedesTheValue() throws {
        let format = try bundle("tr").localizedString(forKey: "%lld%%", value: nil, table: "Localizable")
        XCTAssertEqual(String(format: format, Int64(23)), "%23")
    }
}
