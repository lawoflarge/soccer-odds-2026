// ios/SoccerOdds2026/Store/ProStore.swift
import StoreKit
import Observation
import Foundation

/// On-device Pro-unlock state driven by StoreKit 2.
/// Inject via .environment(proStore) in App.swift; read as @Environment(ProStore.self).
@MainActor
@Observable
final class ProStore {

    // MARK: - Public interface

    nonisolated static let productID = "pro_unlock"

    /// True when the user has a verified non-consumable entitlement for pro_unlock.
    var isPro: Bool { access == .active }

    // Keep an outstanding request across paywall presentations. StoreKit
    // delivers approval through Transaction.updates, sometimes much later.
    @ObservationIgnored private let defaults: UserDefaults
    private static let approvalKey = "proUnlock.awaitingApproval"
    private(set) var isAwaitingApproval: Bool {
        didSet {
            defaults.set(isAwaitingApproval, forKey: Self.approvalKey)
            canConfirmDecline = false
        }
    }
    private(set) var canConfirmDecline = false
    private var isPresentingPurchase = false
    // The store outlives each individual paywall, including a dismissed one.
    private var isRestoring = false
    private var hasAccessResult = false
    var canStartRestore: Bool { !isRestoring && !isPresentingPurchase }
    var hasSettledFreeAccess: Bool {
        hasAccessResult && access == .none && !isAwaitingApproval && canStartRestore
    }
    var canStartCheckout: Bool { hasSettledFreeAccess }
    var checkoutNotice: String? {
        if access == .unverified { return ProStoreError.verificationFailed.errorDescription }
        if isAwaitingApproval { return String(localized: "Purchase pending. Use Restore after approval or denial.") }
        return nil
    }

    /// Loaded StoreKit products (populated by loadProducts()).
    var products: [Product] = []

    // MARK: - Private

    @ObservationIgnored private nonisolated(unsafe) var updatesTask: Task<Void, Never>?
    private var access: AccessStatus = .none
    @ObservationIgnored private var accessRevision = 0

    private func apply(_ value: AccessStatus) {
        accessRevision += 1
        hasAccessResult = true
        if value == .active { isAwaitingApproval = false }
        if value == .unverified { canConfirmDecline = false }
        access = value
    }

    // MARK: - Init / deinit

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        isAwaitingApproval = defaults.bool(forKey: Self.approvalKey)
        #if DEBUG
        // Offline fixtures must never observe purchases or clear a pending approval.
        if ProcessInfo.processInfo.arguments.contains("-screenshotData") {
            if ProcessInfo.processInfo.arguments.contains("-proUnlocked") { access = .active }
            return
        }
        #endif
        updatesTask = observeTransactions()
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-proUnlocked") { apply(.active) }
        #endif
    }

    deinit {
        updatesTask?.cancel()
    }

    // MARK: - Load products

    /// Fetches the pro_unlock Product from StoreKit (sandbox or production).
    func loadProducts() async {
        do {
            products = try await Product.products(for: [Self.productID])
        } catch {
            products = []
        }
    }

    // MARK: - Purchase

    enum PurchaseStatus { case priceLoaded, unlocked, pending, cancelled, inProgress }

    /// Only buy the offer that was rendered when the user tapped. A tap on
    /// Load price always needs a second, explicit tap to begin checkout.
    func respond(to displayed: Product?) async throws -> PurchaseStatus {
        guard !isPro else { return .unlocked }
        guard access != .unverified else { throw ProStoreError.verificationFailed }
        guard !isAwaitingApproval else { return .pending }
        guard canStartCheckout else { return .inProgress }
        guard let displayed else {
            await loadProducts()
            guard products.contains(where: { $0.id == Self.productID }) else {
                throw ProStoreError.productNotFound
            }
            return .priceLoaded
        }
        guard displayed.id == Self.productID,
              let product = products.first(where: { $0.id == Self.productID }),
              product.price == displayed.price,
              product.displayPrice == displayed.displayPrice,
              product.priceFormatStyle.currencyCode == displayed.priceFormatStyle.currencyCode else {
            throw ProStoreError.productNotFound
        }
        isPresentingPurchase = true
        defer { isPresentingPurchase = false }
        let result = try await product.purchase()
        switch result {
        case .success(let verification):
            switch verification {
            case .verified(let transaction):
                guard transaction.productID == Self.productID, transaction.revocationDate == nil else {
                    if isPro { return .unlocked }
                    apply(.unverified)
                    throw ProStoreError.verificationFailed
                }
                apply(.active)
                await transaction.finish()
                return .unlocked
            case .unverified:
                if isPro { return .unlocked }
                apply(.unverified)
                throw ProStoreError.verificationFailed
            }
        case .pending:
            if isPro { return .unlocked }
            isAwaitingApproval = true
            guard access != .unverified else { throw ProStoreError.verificationFailed }
            return .pending
        case .userCancelled:
            return .cancelled
        @unknown default:
            if isPro { return .unlocked }
            apply(.unverified)
            throw ProStoreError.verificationFailed
        }
    }

    // MARK: - Restore

    /// Forces an App Store sync and re-checks entitlements. Apple-required restore path.
    func restore(sync: () async throws -> Void = { try await AppStore.sync() }) async throws {
        guard canStartRestore else { return }
        isRestoring = true
        defer { isRestoring = false }
        canConfirmDecline = false
        try await sync()
        let status = await refreshEntitlements()
        if status == .unverified { throw ProStoreError.verificationFailed }
        // An empty sync alone cannot distinguish a pending request from a
        // declined one. Only the person who saw the denial can clear it.
        canConfirmDecline = hasAccessResult && isAwaitingApproval && status == .none
    }

    func clearDeclinedRequest() {
        guard canConfirmDecline, hasAccessResult, canStartRestore, isAwaitingApproval, access == .none else { return }
        isAwaitingApproval = false
    }

    // MARK: - Entitlement refresh

    enum AccessStatus {
        case none, unverified, active

        mutating func record(productID: String, verified: Bool, revoked: Bool) {
            guard productID == ProStore.productID, self != .active else { return }
            if !verified { self = .unverified }
            else if !revoked { self = .active }
        }
    }

    @discardableResult
    func refreshEntitlements() async -> AccessStatus {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-proUnlocked") { apply(.active); return .active }
        #endif
        return await refreshEntitlements(read: Self.currentAccess)
    }

    @discardableResult
    func refreshEntitlements(read: () async -> AccessStatus) async -> AccessStatus {
        // A later restore supersedes an older launch scan, even if the
        // older scan completes first. Transaction updates invalidate both.
        accessRevision += 1
        hasAccessResult = false
        let revision = accessRevision
        let status = await read()
        if revision == accessRevision { apply(status) }
        return access
    }

    private static func currentAccess() async -> AccessStatus {
        var status = AccessStatus.none
        for await result in Transaction.currentEntitlements {
            switch result {
            case .verified(let tx):
                status.record(productID: tx.productID, verified: true, revoked: tx.revocationDate != nil)
            case .unverified(let tx, _):
                status.record(productID: tx.productID, verified: false, revoked: false)
            }
        }
        return status
    }

    // MARK: - Transaction observer

    /// Long-lived Task that processes Transaction.updates for the lifetime of ProStore.
    @discardableResult
    func observeTransactions() -> Task<Void, Never> {
        Task { [weak self] in
            for await result in Transaction.updates {
                guard let self else { break }
                switch result {
                case .verified(let tx) where tx.productID == Self.productID:
                    self.apply(tx.revocationDate == nil ? .active : .none)
                    await tx.finish()
                case .unverified(let tx, _) where tx.productID == Self.productID && !self.isPro:
                    self.apply(.unverified)
                default: continue
                }
            }
        }
    }
}

// MARK: - Errors

enum ProStoreError: LocalizedError {
    case productNotFound
    case verificationFailed

    var errorDescription: String? {
        switch self {
        case .productNotFound: String(localized: "The App Store price is unavailable. Try again later.")
        case .verificationFailed: String(localized: "The purchase could not be verified. Try restoring it.")
        }
    }
}
