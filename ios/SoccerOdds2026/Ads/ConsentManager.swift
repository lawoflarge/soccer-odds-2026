import Foundation
import GoogleMobileAds
import UserMessagingPlatform
import AppTrackingTransparency
import UIKit

/// Drives the EEA consent + ATT flow, then starts the Mobile Ads SDK.
/// Order: UMP consent form (GDPR) → ATT prompt → start ads when consent allows.
@MainActor
@Observable
final class ConsentManager {
    @ObservationIgnored private weak var store: ProStore?
    private var allowed = false
    var canRequestAds: Bool { allowed && store?.hasSettledFreeAccess == true }
    private var bootstrapping = false
    private(set) var presentingPrompt = false
    private(set) var checkingPrivacyOptions = false
    var requesting: Bool { bootstrapping || checkingPrivacyOptions }
    private(set) var privacyOptionsRequired: Bool?
    private(set) var privacyOptionsUnavailable = false
    private var started = false

    func canOpenPrivacyOptions(for store: ProStore) -> Bool {
        store.canStartRestore && !requesting && privacyOptionsRequired != false
    }


    #if DEBUG
    /// Screenshot harness: fully inert. We must NOT touch UMP and must keep canRequestAds
    /// false so AdBannerView never renders. A rendered banner calls banner.load(), which
    /// starts the Mobile Ads SDK and auto-presents the EEA consent form, blocking the UI.
    func bootstrapForScreenshots() {
        privacyOptionsRequired = false
    }
    #endif

    func bootstrap(for store: ProStore) async {
        #if DEBUG
        let process = ProcessInfo.processInfo
        guard !process.arguments.contains("-screenshotData"),
              process.environment["XCTestConfigurationFilePath"] == nil else { return }
        #endif
        guard store.hasSettledFreeAccess, !requesting, !started else { return }
        self.store = store
        bootstrapping = true
        defer { bootstrapping = false }
        do {
            privacyOptionsRequired = try await Self.checkRequirement()
            privacyOptionsUnavailable = false
        } catch { return }

        guard store.hasSettledFreeAccess, !Task.isCancelled,
              UIApplication.shared.applicationState == .active,
              let root = Self.topViewController() else { return }
        // The SDK may present a form after loading it. Keep StoreKit dialogs out
        // of that window, without blocking checkout during the network lookup.
        presentingPrompt = true
        defer { presentingPrompt = false }
        do {
            try await ConsentForm.loadAndPresentIfRequired(from: root)
        } catch { return }

        privacyOptionsRequired = Self.requirement
        guard store.hasSettledFreeAccess, !Task.isCancelled,
              UIApplication.shared.applicationState == .active,
              ConsentInformation.shared.canRequestAds else { return }
        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            ATTrackingManager.requestTrackingAuthorization { _ in cont.resume() }
        }

        guard store.hasSettledFreeAccess else { return }
        applyConsent()
    }

    private static var requirement: Bool? {
        switch ConsentInformation.shared.privacyOptionsRequirementStatus {
        case .required: return true
        case .notRequired: return false
        default: return nil
        }
    }

    private static func checkRequirement() async throws -> Bool? {
        try await ConsentInformation.shared.requestConsentInfoUpdate(with: RequestParameters())
        return requirement
    }

    /// Paying users can change a previous choice without starting ads or asking for tracking.
    func presentPrivacyOptions() async {
        await updatePrivacyOptions(check: { try await Self.checkRequirement() }) {
            guard !Task.isCancelled, UIApplication.shared.applicationState == .active,
                  let root = Self.topViewController() else { throw CancellationError() }
            try await ConsentForm.presentPrivacyOptionsForm(from: root)
        }
    }

    func updatePrivacyOptions(check: () async throws -> Bool?, present: () async throws -> Void) async {
        guard !Task.isCancelled, !requesting, privacyOptionsRequired != false else { return }
        checkingPrivacyOptions = true
        defer { checkingPrivacyOptions = false }
        privacyOptionsUnavailable = false
        allowed = false
        do {
            if privacyOptionsRequired == nil { privacyOptionsRequired = try await check() }
            try Task.checkCancellation()
            guard privacyOptionsRequired == true else {
                privacyOptionsUnavailable = privacyOptionsRequired == nil
                return
            }
            presentingPrompt = true
            defer { presentingPrompt = false }
            try await present()
            if started { applyConsent() }
        } catch is CancellationError {
            return
        } catch {
            privacyOptionsUnavailable = !Task.isCancelled
        }
    }

    private func applyConsent() {
        guard !Task.isCancelled, UIApplication.shared.applicationState == .active,
              store?.hasSettledFreeAccess == true else { return }
        let authorized = ConsentInformation.shared.canRequestAds
        if authorized && !started {
            started = true
            AdGate.bumpSession()
            MobileAds.shared.start(completionHandler: { _ in })
        }
        allowed = authorized && started
    }

    static func topViewController() -> UIViewController? {
        let root = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first(where: { $0.isKeyWindow && $0.windowScene?.activationState == .foregroundActive })?
            .rootViewController
        var top = root
        while let presented = top?.presentedViewController { top = presented }
        return top
    }
}
