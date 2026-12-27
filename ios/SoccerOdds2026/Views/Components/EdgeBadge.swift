// ios/SoccerOdds2026/Views/Components/EdgeBadge.swift
import SwiftUI

/// The comparison is an estimate based on archived lines.
struct EdgeBadge: View {
    let edge: MatchEdge?        // MatchEdge = Plan-4-Typ {side: String, valuePct: Double}

    var body: some View {
        if let e = edge {
            HStack(spacing: 4) {
                Image(systemName: "bolt.fill")
                    .font(.caption2)
                Text("\(sideLabel(e.side)) · +\(Pct.percent(e.valuePct, digits: 1)) est.")
                    .font(.system(.caption, design: .rounded).weight(.bold))
            }
            .foregroundStyle(Theme.gold)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Theme.gold.opacity(0.15), in: Capsule())
        }
    }

    private func sideLabel(_ side: String) -> String {
        switch side {
        case "home": String(localized: "Home")
        case "draw": String(localized: "Draw")
        case "away": String(localized: "Away")
        default: side
        }
    }
}
