// ios/SoccerOdds2026/Views/Components/ReachFunnel.swift
import SwiftUI

/// Horizontaler Balken-Funnel fuer Monte-Carlo-Reichweiten.
/// rounds: geordnete Liste von (Label, Prozentwert).
struct ReachFunnel: View {
    let rounds: [(label: String, pct: Double)]   // z.B. [("R32",100),("R16",82),...]

    @State private var appeared = false

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.s2) {
            ForEach(Array(rounds.enumerated()), id: \.offset) { idx, r in
                HStack(spacing: Theme.s3) {
                    Text(roundLabel(r.label))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(width: 92, alignment: .leading)
                    GeometryReader { geo in
                        let w = geo.size.width * (appeared ? r.pct / 100 : 0)
                        let color = r.label == "Title" ? Theme.gold : Theme.accent
                        RoundedRectangle(cornerRadius: 4)
                            .fill(color.opacity(0.85))
                            .frame(width: max(w, 2))
                            .animation(.spring(duration: 0.6, bounce: 0.15).delay(Double(idx) * 0.08),
                                       value: appeared)
                    }
                    .frame(height: 18)
                    Text(Pct.percent(r.pct, digits: 1))
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: true, vertical: false)
                        .frame(minWidth: 52, alignment: .trailing)
                }
            }
        }
        .onAppear { appeared = true }
    }

    private func roundLabel(_ id: String) -> String {
        switch id {
        case "R32": Theme.phaseLabel("round_of_32")
        case "R16": Theme.phaseLabel("round_of_16")
        case "QF": Theme.phaseLabel("qf")
        case "SF": Theme.phaseLabel("sf")
        case "Final": Theme.phaseLabel("final")
        case "Title": String(localized: "Champion")
        default: id
        }
    }
}
