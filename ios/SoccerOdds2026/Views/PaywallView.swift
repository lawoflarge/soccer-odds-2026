// ios/SoccerOdds2026/Views/PaywallView.swift
import SwiftUI
import StoreKit

/// Paywall (Stil B — Stadion Premium): dunkel, Gold-Akzent #ffd24a, Liquid-Glass-Karte.
/// Shown modally when the user taps a locked Pro feature.
struct PaywallView: View {

    @Environment(ProStore.self) private var store
    @Environment(ConsentManager.self) private var consent
    @Environment(\.dismiss) private var dismiss

    @State private var isPurchasing = false
    @State private var isRestoring  = false
    @State private var errorMessage: String?

    // MARK: - Pro feature list

    private let features: [(icon: String, title: LocalizedStringKey, subtitle: LocalizedStringKey)] = [
        ("chart.line.uptrend.xyaxis",     "Pregame odds comparison", "See historical estimates on 84 matches"),
        ("arrow.up.arrow.down",           "Odds history",           "Explore changes leading up to kickoff"),
        ("trophy.fill",                   "Tournament simulation",  "See the outlook from 10,000 runs before the first game"),
        ("bolt.fill",                     "Expected goals",         "Compare xG and the chances of over 1.5 or 3.5 goals"),
        ("checkmark.seal.fill",           "Full track record",      "See the over 2.5 goals scorecard for all 104 matches"),
        ("nosign",                        "Ad-free",                "Remove banners and full-screen ads"),
    ]

    // MARK: - Body

    var body: some View {
        ZStack {
            background

            ScrollView {
                VStack(spacing: 0) {
                    closeButton
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .padding(.horizontal, 20)
                        .padding(.top, 16)

                    heroSection
                        .padding(.top, 8)

                    featureList
                        .padding(.top, 28)

                    trustAnchor
                        .padding(.top, 24)

                    purchaseButton
                        .padding(.top, 32)
                        .padding(.horizontal, 24)

                    restoreButton
                        .padding(.top, 12)

                    legalNote
                        .padding(.top, 16)
                        .padding(.bottom, 40)
                }
            }
        }
        .preferredColorScheme(.dark)
        .onChange(of: store.isPro, initial: true) { _, unlocked in
            if unlocked { dismiss() }
        }
        .task {
            if !store.isPro { await store.loadProducts() }
        }
    }

    // MARK: - Sub-views

    private var background: some View {
        LinearGradient(
            colors: [Color(hex: "0f1419"), Color(hex: "1d2b1f")],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .ignoresSafeArea()
    }

    private var closeButton: some View {
        Button {
            dismiss()
        } label: {
            Image(systemName: "xmark.circle.fill")
                .font(.title2)
                .foregroundStyle(.white.opacity(0.5))
        }
        .accessibilityLabel("Close")
    }

    private var heroSection: some View {
        VStack(spacing: 10) {
            Image(systemName: "trophy.fill")
                .font(.system(size: 48, weight: .bold))
                .foregroundStyle(Color(hex: "ffd24a"))
                .symbolEffect(.pulse, options: .repeating)

            Text("Soccer Odds Pro")
                .font(.system(.title, design: .rounded, weight: .bold))
                .foregroundStyle(.white)

            Text("Explore the 2026 pregame archive")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.65))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
        }
    }

    private var featureList: some View {
        VStack(spacing: 0) {
            ForEach(features, id: \.icon) { f in
                featureRow(icon: f.icon, title: f.title, subtitle: f.subtitle)
                if f.icon != features.last?.icon {
                    Divider()
                        .background(.white.opacity(0.1))
                        .padding(.leading, 60)
                }
            }
        }
        .padding(.horizontal, 16)
        .background {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .stroke(.white.opacity(0.12), lineWidth: 1)
                )
        }
        .padding(.horizontal, 16)
    }

    private func featureRow(icon: String, title: LocalizedStringKey, subtitle: LocalizedStringKey) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Color(hex: "ffd24a"))
                .frame(width: 32)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(.subheadline, weight: .semibold))
                    .foregroundStyle(.white)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.55))
            }

            Spacer()

            Image(systemName: "checkmark")
                .font(.caption.bold())
                .foregroundStyle(Color(hex: "3ad17f"))
        }
        .padding(.vertical, 14)
        .padding(.horizontal, 16)
    }

    private var trustAnchor: some View {
        HStack(spacing: 10) {
            Image(systemName: "chart.bar.xaxis")
                .foregroundStyle(Color(hex: "ffd24a"))
            Text("Historical forecasts use regulation time. You can already reveal the 90-minute score for free.")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.6))
                .multilineTextAlignment(.leading)
        }
        .padding(.horizontal, 28)
    }

    private var purchaseButton: some View {
        let offer = store.products.first(where: { $0.id == ProStore.productID })
        let buttonTitle = if let price = offer?.displayPrice {
            String(localized: "Unlock Pro for \(price)")
        } else {
            String(localized: "Load price")
        }
        return Button {
            Task { await doPurchase(offer) }
        } label: {
            HStack {
                if isPurchasing {
                    ProgressView()
                        .tint(.black)
                } else {
                    Text(buttonTitle)
                        .font(.system(.body, weight: .bold))
                        .foregroundStyle(.black)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 12)
            .frame(minHeight: 54)
            .background(Color(hex: "ffd24a"))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .disabled(isPurchasing || isRestoring || consent.presentingPrompt || !store.canStartCheckout)
        .accessibilityLabel(buttonTitle)
    }

    private var restoreButton: some View {
        Button {
            Task { await doRestore() }
        } label: {
            if isRestoring {
                ProgressView().tint(.white)
            } else {
                Text("Restore Purchase")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.55))
            }
        }
        .disabled(isPurchasing || isRestoring || consent.presentingPrompt || !store.canStartRestore)
    }

    private var legalNote: some View {
        VStack(spacing: 8) {
            if let msg = errorMessage ?? store.checkoutNotice {
                Text(msg)
                    .font(.caption)
                    .foregroundStyle(.white)
            }
            if store.canConfirmDecline {
                Button("My request was declined. Clear reminder.") {
                    store.clearDeclinedRequest()
                    errorMessage = nil
                }
                .disabled(isRestoring || isPurchasing || !store.canStartRestore)
            }
            Text("One-time purchase. No subscription. Restore on other devices with the same Apple Account.")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.75))
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 24)
    }

    // MARK: - Actions

    private func doPurchase(_ offer: Product?) async {
        guard !isPurchasing, !isRestoring, !consent.presentingPrompt else { return }
        isPurchasing = true
        errorMessage = nil
        defer { isPurchasing = false }
        do {
            _ = try await store.respond(to: offer)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func doRestore() async {
        guard !isPurchasing, !isRestoring, !consent.presentingPrompt else { return }
        isRestoring = true
        errorMessage = nil
        defer { isRestoring = false }
        do {
            try await store.restore()
            if store.canStartCheckout { errorMessage = String(localized: "No Pro purchase was found for this Apple Account.") }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - Hex color helper (local, avoids Theme dependency)

private extension Color {
    init(hex: String) {
        let v = UInt64((Scanner(string: hex).scanUInt64(representation: .hexadecimal) ?? 0) &
                       (hex.count == 6 ? 0xFFFFFF : 0xFFFFFFFF))
        let r, g, b: Double
        if hex.count == 6 {
            (r, g, b) = (Double((v >> 16) & 0xFF)/255, Double((v >> 8) & 0xFF)/255, Double(v & 0xFF)/255)
        } else {
            (r, g, b) = (Double((v >> 24) & 0xFF)/255, Double((v >> 16) & 0xFF)/255, Double((v >> 8) & 0xFF)/255)
        }
        self.init(red: r, green: g, blue: b)
    }
}

// MARK: - Preview

#Preview {
    PaywallView()
        .environment(ProStore())
        .environment(ConsentManager())
}
