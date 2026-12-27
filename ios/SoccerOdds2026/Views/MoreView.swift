// ios/SoccerOdds2026/Views/MoreView.swift
import SwiftUI
import CrossPromotionUI

struct MoreView: View {
    var isActive = true
    @State private var promotions = AppPromotions.makeStore()
    @Environment(ProStore.self) private var store
    @Environment(ConsentManager.self) private var consent
    @Environment(\.scenePhase) private var scenePhase
    @State private var showPaywall = false
    @State private var privacyRequested = false

    private var mayPresentPrivacy: Bool {
        privacyRequested && isActive && !showPaywall && scenePhase == .active && store.canStartRestore
    }

    var body: some View {
        NavigationStack {
            PromotionViewport { viewport in
            List {
                // Pro-Status-Banner
                Section {
                    if store.isPro {
                        proActiveRow
                    } else {
                        proUpgradeRow
                    }
                }

                // Navigation
                Section("Analytics") {
                    NavigationLink { TrackRecordView() } label: {
                        Label("Track Record", systemImage: "chart.bar.fill")
                    }
                }

                if store.hasSettledFreeAccess, let promotions {
                    AppPromotionSection(store: promotions, viewport: isActive && !showPaywall ? viewport : .zero)
                }

                Section("Support") {
                    Link(destination: URL(string: "https://soccer-odds-2026.vercel.app/privacy.html")!) {
                        Label("Privacy Policy", systemImage: "hand.raised.fill")
                    }
                    if consent.privacyOptionsRequired != false {
                        Button { privacyRequested = true } label: {
                            Label("Ad Privacy Options", systemImage: "hand.raised.circle.fill")
                        }
                        .disabled(privacyRequested || !consent.canOpenPrivacyOptions(for: store))
                    }
                    if consent.privacyOptionsUnavailable {
                        Text("Ad privacy options are unavailable right now.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    Link(destination: URL(string: "https://www.begambleaware.org")!) {
                        Label("BeGambleAware.org", systemImage: "exclamationmark.shield.fill")
                    }
                    Link(destination: URL(string: "https://www.ncpgambling.org")!) {
                        Label("ncpgambling.org (US)", systemImage: "exclamationmark.shield")
                    }
                }

                Section("About") {
                    Label("Soccer Odds 2026", systemImage: "soccerball")
                    Text("Historical forecasts use a Poisson goal model and consensus odds. Soccer Odds 2026 is independent of all governing bodies.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("This app offers no real-money gaming and accepts no bets. All information is for entertainment and informational purposes only.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("Regulation scores come from the public-domain openfootball archive. They include stoppage time and exclude extra time and penalties.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("More")
            .scrollContentBackground(.hidden)
            .background(Theme.depthBase.ignoresSafeArea())
            .sheet(isPresented: $showPaywall) { PaywallView() }
            }
            .promotionLifecycle(store.hasSettledFreeAccess ? promotions : nil,
                                isActive: store.hasSettledFreeAccess && isActive && !showPaywall)
            .task(id: mayPresentPrivacy) {
                guard privacyRequested else { return }
                defer { privacyRequested = false }
                guard mayPresentPrivacy, consent.canOpenPrivacyOptions(for: store), !Task.isCancelled else { return }
                await consent.presentPrivacyOptions()
            }
        }
    }

    private var proActiveRow: some View {
        HStack {
            Image(systemName: "star.fill").foregroundStyle(Theme.gold)
            VStack(alignment: .leading) {
                Text("Pro Unlocked").font(.headline)
                Text("All features active · No ads").font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, Theme.s1)
    }

    private var proUpgradeRow: some View {
        Button { showPaywall = true } label: {
            HStack {
                Image(systemName: "lock.open.fill").foregroundStyle(Theme.gold)
                VStack(alignment: .leading) {
                    Text("Unlock Soccer Odds Pro").font(.headline)
                    if let price = store.products.first?.displayPrice {
                        Text("\(price) · one-time purchase").font(.caption).foregroundStyle(.secondary)
                    } else {
                        Text("One-time purchase · no subscription").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(.secondary).font(.caption)
            }
        }
        .padding(.vertical, Theme.s1)
    }
}
