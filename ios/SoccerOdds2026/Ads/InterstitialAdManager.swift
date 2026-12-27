import SwiftUI
@preconcurrency import GoogleMobileAds

@MainActor enum RootVC {
    static func top() -> UIViewController? {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }.first { $0.isKeyWindow }?.rootViewController
    }
}
@MainActor @Observable
final class InterstitialAdManager: NSObject, FullScreenContentDelegate {
    static let testUnit = "ca-app-pub-3940256099942544/4411468910"     // Google test
    static let releaseUnit = Config.interstitialAdUnitID
    private var ad: InterstitialAd?
    @ObservationIgnored private weak var consent: ConsentManager?
    @ObservationIgnored private var loadTask: Task<Void, Never>?
    private var onDismiss: (() -> Void)?
    var isReady: Bool { ad != nil }
    private var unitID: String {
        #if DEBUG
        return Self.testUnit
        #else
        return Self.releaseUnit
        #endif
    }
    func updatePermission(_ consent: ConsentManager) {
        self.consent = consent
        if consent.canRequestAds {
            preload()
        } else {
            loadTask?.cancel()
            loadTask = nil
            ad = nil
        }
    }

    private func preload() {
        guard consent?.canRequestAds == true, ad == nil, loadTask == nil else { return }
        loadTask = Task { [weak self] in
            guard let self, !Task.isCancelled else { return }
            defer { if !Task.isCancelled { self.loadTask = nil } }
            guard self.consent?.canRequestAds == true else { return }
            let loaded = try? await InterstitialAd.load(with: self.unitID, request: Request())
            guard !Task.isCancelled, self.consent?.canRequestAds == true else { return }
            self.ad = loaded
            loaded?.fullScreenContentDelegate = self
        }
    }
    func present(onDismiss: @escaping () -> Void) {
        guard consent?.canRequestAds == true, let ad, let vc = RootVC.top() else { onDismiss(); return }
        self.onDismiss = onDismiss; ad.present(from: vc)
    }
    private func finish() { ad = nil; preload(); let cb = onDismiss; onDismiss = nil; cb?() }
    nonisolated func adDidDismissFullScreenContent(_ ad: FullScreenPresentingAd) { Task { @MainActor in self.finish() } }
    nonisolated func ad(_ ad: FullScreenPresentingAd, didFailToPresentFullScreenContentWithError error: Error) { Task { @MainActor in self.finish() } }
}
