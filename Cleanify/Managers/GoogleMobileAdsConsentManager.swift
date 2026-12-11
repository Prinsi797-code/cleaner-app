//
//  GoogleMobileAdsConsentManager.swift
//  Cleanify
//

import UIKit
import GoogleMobileAds
import UserMessagingPlatform

extension Notification.Name {
    static let consentStatusChanged = Notification.Name("consentStatusChanged")
}

/// Manages Google User Messaging Platform (UMP) consent gathering and privacy options.
@MainActor
final class GoogleMobileAdsConsentManager: NSObject {
    static let shared = GoogleMobileAdsConsentManager()

    private var isMobileAdsStartCalled = false

    var canRequestAds: Bool {
        ConsentInformation.shared.canRequestAds
    }

    var isPrivacyOptionsRequired: Bool {
        ConsentInformation.shared.privacyOptionsRequirementStatus == .required
    }

    override private init() {
        super.init()
    }

    /// Requests an update of the user's consent information and presents any required consent form.
    /// Should be called on every app launch.
    func gatherConsent(
        from viewController: UIViewController? = nil,
        consentGatheringComplete: @escaping @MainActor (Error?) -> Void
    ) {
        let parameters = RequestParameters()

        #if DEBUG
        // Simulate EEA geography on this test device so the UMP consent popup appears outside Europe.
        // Note: #if DEBUG is excluded from Release/App Store builds, or set geography = .disabled when done testing.
        let debugSettings = DebugSettings()
        var testIdentifiers = ["ACBB7B8F-F4DA-43A9-AD47-9191F041894A"]
        if let idfv = UIDevice.current.identifierForVendor?.uuidString, !testIdentifiers.contains(idfv) {
            testIdentifiers.append(idfv)
        }
        debugSettings.testDeviceIdentifiers = testIdentifiers
        debugSettings.geography = .EEA
        parameters.debugSettings = debugSettings
        print("ℹ️ [UMP] Debug mode enabled -> geography=EEA, testDeviceIdentifiers=\(testIdentifiers)")
        #endif

        ConsentInformation.shared.requestConsentInfoUpdate(with: parameters) { requestConsentError in
            if let requestConsentError {
                print("❌ [UMP] requestConsentInfoUpdate failed: \(requestConsentError.localizedDescription)")
                Task { @MainActor in
                    NotificationCenter.default.post(name: .consentStatusChanged, object: nil)
                    consentGatheringComplete(requestConsentError)
                }
                return
            }

            let info = ConsentInformation.shared
            print("ℹ️ [UMP] Consent info updated -> consentStatus=\(Self.describe(info.consentStatus)), formStatus=\(Self.describe(info.formStatus)), canRequestAds=\(info.canRequestAds), privacyOptionsRequired=\(Self.describe(info.privacyOptionsRequirementStatus))")

            Task { @MainActor in
                do {
                    try await ConsentForm.loadAndPresentIfRequired(from: viewController)
                    print("✅ [UMP] Consent form flow finished -> canRequestAds=\(ConsentInformation.shared.canRequestAds), privacyOptionsRequired=\(ConsentInformation.shared.privacyOptionsRequirementStatus == .required)")
                    NotificationCenter.default.post(name: .consentStatusChanged, object: nil)
                    consentGatheringComplete(nil)
                } catch {
                    print("❌ [UMP] ConsentForm.loadAndPresentIfRequired failed: \(error.localizedDescription)")
                    NotificationCenter.default.post(name: .consentStatusChanged, object: nil)
                    consentGatheringComplete(error)
                }
            }
        }
    }

    /// Presents the privacy options form so users can modify their consent preferences at any time.
    func presentPrivacyOptionsForm(from viewController: UIViewController? = nil) async throws {
        try await ConsentForm.presentPrivacyOptionsForm(from: viewController)
        NotificationCenter.default.post(name: .consentStatusChanged, object: nil)
        if canRequestAds {
            startGoogleMobileAdsSDKIfNeeded()
        }
    }

    /// Starts the Google Mobile Ads SDK once when consent allows requesting ads.
    func startGoogleMobileAdsSDKIfNeeded() {
        guard canRequestAds, !isMobileAdsStartCalled else { return }
        isMobileAdsStartCalled = true
        MobileAds.shared.start(completionHandler: nil)
        AdManager.shared.initializeSDK()
        AppOpenAdManager.shared.fetchAndLoadAd()
    }

    private static func describe(_ status: ConsentStatus) -> String {
        switch status {
        case .unknown: return "unknown(0)"
        case .required: return "required(1)"
        case .notRequired: return "notRequired(2)"
        case .obtained: return "obtained(3)"
        @unknown default: return "unknown(\(status.rawValue))"
        }
    }

    private static func describe(_ status: FormStatus) -> String {
        switch status {
        case .unknown: return "unknown(0)"
        case .available: return "available(1)"
        case .unavailable: return "unavailable(2)"
        @unknown default: return "unknown(\(status.rawValue))"
        }
    }

    private static func describe(_ status: PrivacyOptionsRequirementStatus) -> String {
        switch status {
        case .unknown: return "unknown(0)"
        case .required: return "required(1)"
        case .notRequired: return "notRequired(2)"
        @unknown default: return "unknown(\(status.rawValue))"
        }
    }
}
