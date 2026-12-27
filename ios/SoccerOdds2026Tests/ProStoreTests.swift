// ios/SoccerOdds2026Tests/ProStoreTests.swift
import XCTest
import StoreKit
import StoreKitTest
@testable import SoccerOdds2026

@MainActor
final class ProStoreTests: XCTestCase {

    var session: SKTestSession!

    override func setUp() async throws {
        try await super.setUp()
        session = try SKTestSession(configurationFileNamed: "SoccerOdds2026")
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true
    }

    override func tearDown() async throws {
        session?.clearTransactions()
        session = nil
        try await super.tearDown()
    }

    private func deferredRequest() throws -> SKTestTransaction {
        let matches = session.allTransactions().filter {
            $0.productIdentifier == ProStore.productID && $0.pendingAskToBuyConfirmation
        }
        XCTAssertEqual(matches.count, 1)
        return try XCTUnwrap(matches.first)
    }

    // MARK: - Initial state

    func testAppDelaysAdMeasurementAtLaunch() {
        XCTAssertEqual(Bundle.main.object(forInfoDictionaryKey: "GADDelayAppMeasurementInit") as? Bool, true)
    }

    func testManualPrivacyChoiceDoesNotRequireFreeAccessOrStartAds() async {
        let consent = ConsentManager()
        XCTAssertNil(consent.privacyOptionsRequired)
        var presented = false
        await consent.updatePrivacyOptions(check: { true }) {
            XCTAssertTrue(consent.requesting)
            XCTAssertTrue(consent.presentingPrompt)
            await consent.updatePrivacyOptions(check: { true }) { XCTFail("Duplicate form") }
            presented = true
        }
        XCTAssertTrue(presented)
        XCTAssertEqual(consent.privacyOptionsRequired, true)
        XCTAssertFalse(consent.requesting)
        XCTAssertFalse(consent.presentingPrompt)
        XCTAssertFalse(consent.privacyOptionsUnavailable)
        XCTAssertFalse(consent.canRequestAds)
    }

    func testPrivacyLookupFailureCanRetryAndNoFormDoesNotStartAds() async {
        let consent = ConsentManager()
        await consent.updatePrivacyOptions(check: { throw URLError(.notConnectedToInternet) }) {
            XCTFail("No form before a successful lookup")
        }
        XCTAssertTrue(consent.privacyOptionsUnavailable)
        XCTAssertNil(consent.privacyOptionsRequired)
        await consent.updatePrivacyOptions(check: { false }) { XCTFail("No form here") }
        XCTAssertEqual(consent.privacyOptionsRequired, false)
        XCTAssertFalse(consent.privacyOptionsUnavailable)
        XCTAssertFalse(consent.canRequestAds)
        XCTAssertFalse(consent.requesting)
    }

    func testLeavingDuringPrivacyCheckCancelsPresentation() async {
        let consent = ConsentManager()
        let request = Task {
            await consent.updatePrivacyOptions(check: {
                XCTAssertTrue(consent.checkingPrivacyOptions)
                withUnsafeCurrentTask { $0?.cancel() }
                return true
            }) { XCTFail("Must not show a form after the user leaves") }
        }
        await request.value
        XCTAssertFalse(consent.requesting)
        XCTAssertFalse(consent.privacyOptionsUnavailable)
        XCTAssertFalse(consent.canRequestAds)
    }

    func testFailedPrivacyFormRemainsAvailableForRetry() async {
        let consent = ConsentManager()
        await consent.updatePrivacyOptions(check: { true }) { throw URLError(.timedOut) }
        XCTAssertTrue(consent.privacyOptionsUnavailable)
        XCTAssertEqual(consent.privacyOptionsRequired, true)
        XCTAssertFalse(consent.checkingPrivacyOptions)
        XCTAssertFalse(consent.canRequestAds)
        var shown = false
        await consent.updatePrivacyOptions(check: { XCTFail("Requirement known"); return nil }) {
            shown = true
        }
        XCTAssertTrue(shown)
        XCTAssertFalse(consent.privacyOptionsUnavailable)
    }

    func testInitialStateIsNotPro() async throws {
        let store = ProStore()
        XCTAssertFalse(store.canStartCheckout)
        XCTAssertFalse(store.hasSettledFreeAccess)
        let earlyTap = try await store.respond(to: nil)
        XCTAssertEqual(earlyTap, .inProgress)
        await store.refreshEntitlements()
        XCTAssertFalse(store.isPro, "Fresh store must not be Pro before any purchase")
        XCTAssertTrue(store.canStartCheckout)
        XCTAssertTrue(store.hasSettledFreeAccess)
    }

    func testStoreBlocksAnotherPaywallDuringRestoreAndUnlocksAfterFailedSync() async throws {
        let store = ProStore()
        let consent = ConsentManager()
        await store.refreshEntitlements(read: { .none })
        XCTAssertTrue(store.canStartCheckout)
        do {
            try await store.restore(sync: {
                XCTAssertFalse(store.canStartRestore)
                XCTAssertFalse(consent.canOpenPrivacyOptions(for: store))
                XCTAssertFalse(store.hasSettledFreeAccess)
                XCTAssertFalse(store.canStartCheckout)
                let retry = try await store.respond(to: nil)
                XCTAssertEqual(retry, .inProgress)
                try await store.restore(sync: { XCTFail("Already restoring") })
                throw CancellationError()
            })
            XCTFail("The sync was cancelled")
        } catch is CancellationError {}
        XCTAssertTrue(store.canStartCheckout)
        XCTAssertTrue(store.canStartRestore)
        XCTAssertTrue(consent.canOpenPrivacyOptions(for: store))
        XCTAssertTrue(store.hasSettledFreeAccess)
        XCTAssertTrue(session.allTransactions().isEmpty)
    }

    // MARK: - Purchase sets isPro

    func testPurchaseSetsIsPro() async throws {
        let store = ProStore()
        await store.refreshEntitlements()
        await store.loadProducts()
        XCTAssertFalse(store.products.isEmpty, "products must not be empty after loadProducts")

        let offer = try XCTUnwrap(store.products.first)
        let status = try await store.respond(to: offer)
        XCTAssertEqual(status, .unlocked)
        XCTAssertTrue(store.isPro, "isPro must be true after successful purchase")
    }

    func testAskToBuyOnlyUnlocksAfterApprovalAndSkipsRepeatCheckout() async throws {
        session.askToBuyEnabled = true
        defer { session.askToBuyEnabled = false }
        let suite = "pro-tests-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = ProStore(defaults: defaults)
        await store.refreshEntitlements()
        await store.loadProducts()
        let offer = try XCTUnwrap(store.products.first)
        let status = try await store.respond(to: offer)
        XCTAssertEqual(status, .pending)
        XCTAssertFalse(store.isPro)
        XCTAssertTrue(store.isAwaitingApproval)
        XCTAssertFalse(store.hasSettledFreeAccess)
        XCTAssertFalse(store.canStartCheckout)
        let request = try deferredRequest()
        let pendingIDs = session.allTransactions().map(\.identifier)
        store.products = [] // A repeat tap must stop before even validating the offer.
        let secondTap = try await store.respond(to: offer)
        XCTAssertEqual(secondTap, .pending)
        XCTAssertEqual(session.allTransactions().map(\.identifier), pendingIDs)
        await store.refreshEntitlements()
        XCTAssertTrue(store.isAwaitingApproval)
        XCTAssertFalse(store.isPro)
        XCTAssertEqual(try deferredRequest().identifier, request.identifier)

        try session.approveAskToBuyTransaction(identifier: request.identifier)
        let deadline = ContinuousClock.now + .seconds(5)
        while !store.isPro && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTAssertTrue(store.isPro, "The transaction observer should handle deferred approval")
        XCTAssertFalse(store.isAwaitingApproval)
        XCTAssertFalse(ProStore(defaults: defaults).isAwaitingApproval)
        let prior = session.allTransactions().map(\.identifier)
        store.products = []
        let repeated = try await store.respond(to: offer)
        XCTAssertEqual(repeated, .unlocked)
        XCTAssertEqual(session.allTransactions().map(\.identifier), prior)
    }

    func testAskToBuyDeclineFailsTheOnlyTransactionInTheTestLedger() async throws {
        let suite = "approval-tests-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        session.askToBuyEnabled = true
        defer { session.askToBuyEnabled = false }
        do {
            let store = ProStore(defaults: defaults)
            await store.refreshEntitlements()
            await store.loadProducts()
            let state = try await store.respond(to: XCTUnwrap(store.products.first))
            XCTAssertEqual(state, .pending)
        }
        XCTAssertTrue(ProStore(defaults: defaults).isAwaitingApproval)
        let request = try deferredRequest()
        try session.declineAskToBuyTransaction(identifier: request.identifier)
        let deadline = ContinuousClock.now + .seconds(5)
        while session.allTransactions().contains(where: {
            $0.identifier == request.identifier && $0.pendingAskToBuyConfirmation
        }) && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTAssertFalse(session.allTransactions().contains { $0.pendingAskToBuyConfirmation })
        XCTAssertTrue(session.allTransactions().contains { $0.identifier == request.identifier && $0.state == .failed })
        XCTAssertEqual(session.allTransactions().count, 1)
    }

    // On this simulator StoreKit 2 can return the exact failed test transaction as
    // an active entitlement. Check the denial in the ledger above, then exercise
    // relaunch and a real empty restore in a fresh session with no purchases.
    func testDeclineCanBeClearedAfterRestoreWithoutBuyingAgain() async throws {
        let suite = "restore-tests-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: "proUnlock.awaitingApproval")
        let reopened = ProStore(defaults: defaults)
        XCTAssertTrue(reopened.isAwaitingApproval)
        await reopened.refreshEntitlements(read: { .unverified })
        XCTAssertTrue(reopened.isAwaitingApproval)
        XCTAssertTrue(ProStore(defaults: defaults).isAwaitingApproval)
        await reopened.refreshEntitlements(read: { .none })
        XCTAssertFalse(reopened.canConfirmDecline)
        reopened.clearDeclinedRequest()
        XCTAssertFalse(reopened.canStartCheckout)
        XCTAssertTrue(session.allTransactions().isEmpty)
        try await reopened.restore()
        XCTAssertTrue(session.allTransactions().isEmpty)
        XCTAssertFalse(reopened.canStartCheckout)
        XCTAssertTrue(reopened.canConfirmDecline)
        let previous = session.allTransactions().map(\.identifier)
        reopened.clearDeclinedRequest()
        XCTAssertTrue(reopened.canStartCheckout)
        XCTAssertFalse(reopened.isPro)
        XCTAssertEqual(session.allTransactions().map(\.identifier), previous)
        XCTAssertFalse(ProStore(defaults: defaults).isAwaitingApproval)
    }

    func testUnverifiedAccessBlocksNewPurchaseUntilRechecked() async throws {
        let store = ProStore()
        await store.refreshEntitlements(read: { .unverified })
        XCTAssertFalse(store.hasSettledFreeAccess)
        XCTAssertFalse(store.canStartCheckout)
        do {
            _ = try await store.respond(to: nil)
            XCTFail("Do not start a second payment when verification failed")
        } catch ProStoreError.verificationFailed {}
        XCTAssertTrue(session.allTransactions().isEmpty)
        await store.refreshEntitlements(read: { .active })
        XCTAssertTrue(store.isPro)
        XCTAssertNil(store.checkoutNotice)
    }

    func testEarlierEntitlementReadCannotPreventTheLaterRestoreFromTakingEffect() async {
        let store = ProStore()
        let first = AsyncStream.makeStream(of: ProStore.AccessStatus.self)
        let second = AsyncStream.makeStream(of: ProStore.AccessStatus.self)
        let started = AsyncStream.makeStream(of: Int.self)
        var signals = started.stream.makeAsyncIterator()
        let launch = Task {
            await store.refreshEntitlements(read: {
                started.continuation.yield(1)
                return await first.stream.first(where: { _ in true }) ?? .none
            })
        }
        _ = await signals.next()
        let restore = Task {
            await store.refreshEntitlements(read: {
                started.continuation.yield(2)
                return await second.stream.first(where: { _ in true }) ?? .none
            })
        }
        _ = await signals.next()
        first.continuation.yield(.none)
        _ = await launch.value
        XCTAssertFalse(store.canStartCheckout)
        XCTAssertFalse(store.hasSettledFreeAccess)
        second.continuation.yield(.active)
        _ = await restore.value
        XCTAssertTrue(store.isPro)
        XCTAssertFalse(store.hasSettledFreeAccess)
        await store.refreshEntitlements(read: { .none })
        XCTAssertTrue(store.hasSettledFreeAccess)
    }

    // MARK: - Restore works

    func testLoadPriceTapNeverPurchasesEvenWhenProductsHaveFinishedLoading() async throws {
        let store = ProStore()
        await store.refreshEntitlements()
        let renderedOffer = store.products.first
        XCTAssertNil(renderedOffer)
        await store.loadProducts()
        XCTAssertFalse(store.products.isEmpty)
        let status = try await store.respond(to: renderedOffer)
        XCTAssertEqual(status, .priceLoaded)
        XCTAssertFalse(store.isPro)
        XCTAssertTrue(session.allTransactions().isEmpty)
    }

    func testExpiredOfferCannotOpenCheckout() async throws {
        let store = ProStore()
        await store.refreshEntitlements()
        await store.loadProducts()
        let offer = try XCTUnwrap(store.products.first)
        store.products = []
        do {
            _ = try await store.respond(to: offer)
            XCTFail("An unavailable offer must never open checkout")
        } catch ProStoreError.productNotFound {}
        XCTAssertTrue(session.allTransactions().isEmpty)
    }

    func testOnlyVerifiedActiveProWinsRegardlessOfOrder() {
        var status = ProStore.AccessStatus.none
        status.record(productID: "different", verified: false, revoked: false)
        status.record(productID: "different", verified: true, revoked: false)
        status.record(productID: ProStore.productID, verified: true, revoked: true)
        XCTAssertEqual(status, .none)
        status.record(productID: ProStore.productID, verified: false, revoked: false)
        XCTAssertEqual(status, .unverified)
        status.record(productID: ProStore.productID, verified: true, revoked: false)
        status.record(productID: ProStore.productID, verified: false, revoked: false)
        XCTAssertEqual(status, .active)
    }

    func testRestoreAfterPurchase() async throws {
        // Simulate a prior purchase via SKTestSession, then restore.
        _ = try await session.buyProduct(identifier: ProStore.productID)

        let store = ProStore()
        try await store.restore()
        XCTAssertTrue(store.isPro, "isPro must be true after restore when entitlement exists")
    }

    // MARK: - refreshEntitlements reflects existing entitlement

    func testRefreshEntitlementsPicksUpExistingEntitlement() async throws {
        // The local purchase can return before the entitlement sequence sees it.
        let purchase = try await session.buyProduct(identifier: ProStore.productID)
        let deadline = ContinuousClock.now + .seconds(5)
        var visible = false
        repeat {
            for await case .verified(let transaction) in Transaction.currentEntitlements
            where transaction.id == purchase.id && transaction.revocationDate == nil {
                visible = true
            }
            if !visible { try await Task.sleep(for: .milliseconds(50)) }
        } while !visible && ContinuousClock.now < deadline
        XCTAssertTrue(visible, "The purchased StoreKit fixture must have propagated")

        let store = ProStore()
        await store.refreshEntitlements()
        XCTAssertTrue(store.isPro, "refreshEntitlements must set isPro when currentEntitlements contains pro_unlock")
    }
}
