// ios/SoccerOdds2026/Views/Components/ProGateModifier.swift
import SwiftUI

/// One named upgrade after the free content, without rendering paid data underneath.
struct ProFeatureButton: View {
    let feature: LocalizedStringKey
    @State private var showPaywall = false

    var body: some View {
        Button { showPaywall = true } label: {
            HStack(spacing: Theme.s3) {
                Image(systemName: "lock.fill")
                    .foregroundStyle(Theme.gold)
                VStack(alignment: .leading, spacing: Theme.s1) {
                    Text(feature).font(.subheadline.bold())
                    Text("Unlock with Soccer Odds Pro")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.leading)
                Spacer()
                Image(systemName: "chevron.forward")
                    .foregroundStyle(.secondary)
            }
            .padding(Theme.s4)
            .liquidCard()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $showPaywall) { PaywallView() }
    }
}

/// Blendet Pro-Inhalte aus und fordert zum Kauf auf, solange isPro=false.
/// Nutzung: anyView.lockedIfNotPro()
struct ProGateModifier: ViewModifier {
    @Environment(ProStore.self) private var store
    @State private var showPaywall = false

    func body(content: Content) -> some View {
        let locked = !store.isPro
        content
            .blur(radius: locked ? 8 : 0)
            .accessibilityHidden(locked)
            .overlay {
                if locked {
                    ZStack {
                        RoundedRectangle(cornerRadius: Theme.cardRadius)
                            .fill(.ultraThinMaterial)
                        VStack(spacing: Theme.s2) {
                            Image(systemName: "lock.fill")
                                .font(.title)
                                .foregroundStyle(Theme.gold)
                            Text("Pro Feature")
                                .font(.headline)
                                .foregroundStyle(.primary)
                            Text("Unlock with Soccer Odds Pro")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding(Theme.s4)
                    }
                    .contentShape(Rectangle())
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { showPaywall = true }
                    .onTapGesture { showPaywall = true }
                }
            }
            .animation(.easeInOut(duration: 0.2), value: locked)
            .sheet(isPresented: $showPaywall) { PaywallView() }
    }
}

extension View {
    /// Zeigt Blur + Lock-Overlay, falls ProStore.isPro == false. Tap oeffnet PaywallView.
    func lockedIfNotPro() -> some View {
        modifier(ProGateModifier())
    }
}

/// Lock content only when its index is at/after freeCount (free teaser: first `freeCount` items visible).
struct ConditionalProGate: ViewModifier {
    let index: Int
    let freeCount: Int
    @Environment(ProStore.self) private var store
    @State private var showPaywall = false

    func body(content: Content) -> some View {
        let locked = index >= freeCount && !store.isPro
        content
            .blur(radius: locked ? 6 : 0)
            .accessibilityHidden(locked)
            .overlay {
                if locked {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(.ultraThinMaterial)
                        .overlay {
                            Image(systemName: "lock.fill")
                                .foregroundStyle(Theme.gold)
                        }
                        .contentShape(Rectangle())
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Unlock with Soccer Odds Pro")
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction { showPaywall = true }
                        .onTapGesture { showPaywall = true }
                }
            }
            .animation(.easeInOut(duration: 0.15), value: locked)
            .sheet(isPresented: $showPaywall) { PaywallView() }
    }
}

extension View {
    func lockedIfNotPro(onlyWhenIndex idx: Int, freeCount: Int) -> some View {
        modifier(ConditionalProGate(index: idx, freeCount: freeCount))
    }
}
