import SwiftUI

struct AboutView: View {
    var body: some View {
        NavigationStack {
            List {
                Section("About") {
                    Text("Compare forecasts from before each scheduled kickoff in the 2026 tournament. The tournament simulation reflects the outlook before the opening game.")
                }
                Section("Important") {
                    Text("This app offers no real-money gaming and accepts no bets. All information is for entertainment and informational purposes only.")
                    Text("This independent app has no affiliation with or endorsement from a soccer organization or governing body.")
                }
                Section("Play responsibly") {
                    Link("BeGambleAware.org", destination: URL(string: "https://www.begambleaware.org")!)
                    Link("ncpgambling.org (US)", destination: URL(string: "https://www.ncpgambling.org")!)
                }
                Section("Data") {
                    Text("Estimates use bookmaker odds and a statistical goal model. The pre-tournament simulation used simplified knockout pairings and gave each team an equal chance to advance after a draw.")
                    Text("Regulation scores come from the public-domain openfootball archive. They include stoppage time and exclude extra time and penalties.")
                }
            }
            .navigationTitle("About")
        }
    }
}
