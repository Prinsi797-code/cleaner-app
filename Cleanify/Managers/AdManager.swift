//
//  AdManager.swift
//  Cleanify
//
//  Centralized Ad Manager with Zero-Waste Pool, In-Flight Rescue & Cross-Action Reuse
//

import Foundation
import UIKit
import GoogleMobileAds
import FirebaseRemoteConfig
import FirebaseAnalytics

enum BannerPlacementFormat {
    case adaptive
    case mediumRectangle
}

class AdManager: NSObject, FullScreenContentDelegate, BannerViewDelegate, NativeAdLoaderDelegate {
    static let shared = AdManager()
    static let remoteConfigDidUpdateNotification = Notification.Name("AdManagerRemoteConfigDidUpdate")
    static let rescuedAdDidBecomeAvailableNotification = Notification.Name("AdManagerRescuedAdAvailable")
    static let rewardedAdDidLoadNotification = Notification.Name("AdManagerRewardedAdDidLoad")
    static let rewardedAdDidFailNotification = Notification.Name("AdManagerRewardedAdDidFail")
    
    private let adExpiryInterval: TimeInterval = 55 * 60
    private let defaultOpportunisticInterstitialCooldown: TimeInterval = 20.0
    
    #if DEBUG
    private static let debugTimeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss.SSS"
        return formatter
    }()
    #endif
    
    // Remote Config fetched parameter values (no static defaults)
    var appOpenId: String = ""
    var mainBannerId: String = ""
    var mainInterId: String = ""
    
    // MARK: - Interstitial Properties
    private struct CachedInterstitial {
        let ad: InterstitialAd
        let loadedAt: Date
        let toggleKey: String
        let adUnitID: String
        let requestedScreen: String
    }
    private var interstitialAds: [String: CachedInterstitial] = [:]
    private var interstitialOrder: [String] = []
    private var loadingPlacements: Set<String> = []
    private var inFlightInterstitialOrigins: [String: (adUnitID: String, screen: String)] = [:]
    private var interstitialToggleKeys: [String: String] = [:]
    private var interstitialFallbackKeys: [String: String] = [:]
    private var lastPresentedInterstitial: (placementKey: String, toggleKey: String, screen: String)?
    private var onInterstitialDismissed: (() -> Void)?
    private var pendingInterstitialLoadWaiters: [(Bool) -> Void] = []
    private(set) var isPresentingFullScreenAd = false
    private(set) var lastFullScreenAdShownAt: Date?
    
    // MARK: - Rewarded Properties
    private struct CachedRewarded {
        let ad: RewardedAd
        let loadedAt: Date
        let toggleKey: String?
        let adUnitID: String
        let requestedScreen: String
    }
    private var rewardedAds: [String: CachedRewarded] = [:]
    private var rewardedOrder: [String] = []
    private var loadingRewardPlacements: Set<String> = []
    private var inFlightRewardedOrigins: [String: (adUnitID: String, screen: String)] = [:]
    private var rewardedToggleKeys: [String: String] = [:]
    private var lastPresentedRewarded: (placementKey: String, toggleKey: String?, screen: String)?
    private var activeRewardedOnEarned: (() -> Void)?
    private var activeRewardedOnClosedWithoutReward: (() -> Void)?
    private var pendingRewardedLoadWaiters: [(Bool) -> Void] = []
    private var didEarnCurrentReward = false
    
    // MARK: - Banner Properties
    private struct CachedBanner {
        let banner: BannerView
        var isReady: Bool
        let format: BannerPlacementFormat
        let loadedAt: Date
        let adUnitID: String
        let requestedScreen: String
        let wasRescued: Bool
    }
    private struct PendingBannerRequest {
        weak var owner: UIViewController?
        let format: BannerPlacementFormat
        let screenName: String
        let onReceive: (BannerView) -> Void
        let onFail: () -> Void
    }
    private var preloadedBanners: [String: CachedBanner] = [:]
    private var bannerOrder: [String] = []
    private var loadingBannerViews: [String: BannerView] = [:]
    private var loadingBannerFormats: [String: BannerPlacementFormat] = [:]
    private var loadingBannerOrigins: [String: (adUnitID: String, screen: String)] = [:]
    private var pendingBannerRequests: [String: PendingBannerRequest] = [:]
    
    // MARK: - Native Ad Properties
    private struct CachedNative {
        let ad: NativeAd
        let loadedAt: Date
        let adUnitID: String
        let requestedScreen: String
        let wasRescued: Bool
    }
    private struct PendingNativeRequest {
        weak var owner: UIViewController?
        let placementIdKey: String
        let screenName: String
        let onReceive: (NativeAd) -> Void
        let onFail: () -> Void
    }
    private var preloadedNativeAds: [String: CachedNative] = [:]
    private var nativeOrder: [String] = []
    private var nativeAdLoaders: [String: AdLoader] = [:]
    private var loadingNativeOrigins: [String: (placementIdKey: String, adUnitID: String, screen: String)] = [:]
    private var pendingNativeRequests: [String: PendingNativeRequest] = [:]
    
    private var placementToggleKeys: [String: String] = [:]
    private(set) var hasFetchedRemoteConfig = false
    private var lastRemoteConfigFetchAt: Date?
    private let remoteConfigSessionMinInterval: TimeInterval = 300
    private var isFetchingRemoteConfig = false
    private var hasConfiguredRemoteConfigSettings = false
    private var pendingRemoteConfigCompletions: [() -> Void] = []
    private let loggedNativeDisplayScreens = NSMapTable<NativeAd, NSString>.weakToStrongObjects()
    private var hasRootBottomNativeAdDisplayed = false
    
    override private init() {
        super.init()
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handlePremiumStatusChanged),
            name: .premiumStatusChanged,
            object: nil
        )
    }
    
    deinit {
        NotificationCenter.default.removeObserver(self)
    }
    
    @objc private func handlePremiumStatusChanged() {
        if PremiumManager.shared.isPremium {
            clearAllCachedAds()
        }
    }
    
    func makeAdRequest() -> Request {
        let request = Request()
        let extras = Extras()
        extras.additionalParameters = [
            "hl": LocalizationManager.shared.currentLanguage.adMobLanguageCode
        ]
        request.register(extras)
        return request
    }
    
    // MARK: - Logging & Pool State
    
    func adFlowLog(_ stage: String, _ message: String) {
        #if DEBUG
        let ts = Self.debugTimeFormatter.string(from: Date())
        let poolState = "pool[I:\(interstitialAds.count) N:\(preloadedNativeAds.count) B:\(preloadedBanners.count) R:\(rewardedAds.count)]"
        print("[AD_FLOW] \(ts) \(stage) | \(message) | \(poolState)")
        #endif
    }
    
    func logScreenDisplay(format: String, key: String, on vc: UIViewController?) {
        let screen = Self.screenName(from: vc)
        adFlowLog("👀 SHOWN_ON_UI", "format=\(format) key='\(key)' screen=\(screen)")
    }
    
    func markNativeDisplayIfFirstTime(_ nativeAd: NativeAd, on vc: UIViewController?) -> Bool {
        let screen = Self.screenName(from: vc) as NSString
        if let previous = loggedNativeDisplayScreens.object(forKey: nativeAd), previous == screen {
            return false
        }
        loggedNativeDisplayScreens.setObject(screen, forKey: nativeAd)
        return true
    }
    
    func noteRootBottomNativeDisplayed() {
        hasRootBottomNativeAdDisplayed = true
    }
    
    func clearAllCachedAds() {
        let droppedCount = interstitialAds.count + rewardedAds.count + preloadedBanners.count + preloadedNativeAds.count
        if droppedCount > 0 {
            adFlowLog("🗑️ WASTED_CLEARED", "cleared=\(droppedCount) cached ads (reason=clearAllCachedAds/Premium)")
        }
        
        interstitialAds.removeAll()
        interstitialOrder.removeAll()
        loadingPlacements.removeAll()
        inFlightInterstitialOrigins.removeAll()
        
        rewardedAds.removeAll()
        rewardedOrder.removeAll()
        loadingRewardPlacements.removeAll()
        inFlightRewardedOrigins.removeAll()
        
        preloadedBanners.removeAll()
        bannerOrder.removeAll()
        loadingBannerViews.removeAll()
        loadingBannerFormats.removeAll()
        loadingBannerOrigins.removeAll()
        pendingBannerRequests.removeAll()
        
        preloadedNativeAds.removeAll()
        nativeOrder.removeAll()
        nativeAdLoaders.removeAll()
        loadingNativeOrigins.removeAll()
        pendingNativeRequests.removeAll()
        loggedNativeDisplayScreens.removeAllObjects()
        hasRootBottomNativeAdDisplayed = false
    }
    
    // MARK: - Active VC & Presentation Helpers
    
    static func isValidAdUnitID(_ id: String) -> Bool {
        let trimmed = id.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty && trimmed != "(empty string)" && (trimmed.contains("ca-app-pub-") || trimmed.contains("/"))
    }
    
    static func isViewControllerActive(_ vc: UIViewController) -> Bool {
        if vc.isBeingDismissed || vc.isMovingFromParent { return false }
        if vc.viewIfLoaded?.window != nil { return true }
        
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let isWindowRoot = scenes.contains { scene in
            scene.windows.contains { $0.rootViewController === vc }
        }
        if isWindowRoot { return true }
        if let nav = vc.navigationController, nav.viewControllers.contains(vc) { return true }
        if vc.presentingViewController != nil || vc.parent != nil { return true }
        return false
    }
    
    private static func fallbackRootViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let activeScene = scenes.first(where: { $0.activationState == .foregroundActive || $0.activationState == .foregroundInactive }) ?? scenes.first
        return activeScene?.windows.first(where: { $0.isKeyWindow })?.rootViewController ?? activeScene?.windows.first?.rootViewController
    }
    
    func topMostPresenter(from fallback: UIViewController? = nil) -> UIViewController? {
        let base = fallback ?? Self.fallbackRootViewController()
        guard var topVC = Self.fallbackRootViewController() ?? base else {
            return fallback
        }
        while let presented = topVC.presentedViewController, !presented.isBeingDismissed {
            topVC = presented
        }
        return topVC
    }
    
    static func isOnboardingOrPaywall(_ vc: UIViewController) -> Bool {
        if vc is Onboarding1VC || vc is Onboarding2VC || vc is Onboarding3VC || vc is Onboarding4VC {
            return true
        }
        if #available(iOS 15.0, *), vc is PaywallViewController {
            return true
        }
        return false
    }
    
    func canPresentFullScreen(from vc: UIViewController) -> Bool {
        guard !PremiumManager.shared.isPremium,
              GoogleMobileAdsConsentManager.shared.canRequestAds,
              !isPresentingFullScreenAd,
              !GoogleMobileAdsConsentManager.shared.isConsentFormPresented else {
            return false
        }
        guard vc.viewIfLoaded?.window != nil else { return false }
        if let tab = vc.tabBarController,
           let selected = tab.selectedViewController {
            let vcRootInTab = vc.navigationController ?? vc
            if vcRootInTab !== selected && !selected.children.contains(vc) {
                return false
            }
        }
        guard let presenter = topMostPresenter(from: vc) else { return false }
        if Self.isOnboardingOrPaywall(presenter) { return false }
        if presenter.isBeingPresented || presenter.isBeingDismissed { return false }
        return presenter.viewIfLoaded?.window != nil
    }
    
    func noteFullScreenAdShown() {
        lastFullScreenAdShownAt = Date()
    }
    
    func setFullScreenAdPresenting(_ presenting: Bool) {
        isPresentingFullScreenAd = presenting
        if !presenting {
            lastFullScreenAdShownAt = Date()
        }
    }
    
    // MARK: - Remote Config Helpers & Paid Event Tracking
    
    func resolveAdUnitID(primaryKey: String, fallbackKeys: [String] = []) -> String {
        let rc = RemoteConfig.remoteConfig()
        for key in [primaryKey] + fallbackKeys {
            let id = (rc.configValue(forKey: key).stringValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if Self.isValidAdUnitID(id) {
                return id
            }
        }
        return ""
    }
    
    static func screenName(from vc: UIViewController?) -> String {
        guard let vc = vc else { return "UnknownScreen" }
        if let nav = vc as? UINavigationController, let top = nav.visibleViewController ?? nav.topViewController {
            return screenName(from: top)
        }
        if let tab = vc as? UITabBarController, let selected = tab.selectedViewController {
            return screenName(from: selected)
        }
        if let childTab = vc.children.compactMap({ $0 as? UITabBarController }).first {
            return screenName(from: childTab)
        }
        return String(describing: type(of: vc))
    }
    
    private static func cleanActionName(_ action: String) -> String {
        return action.replacingOccurrences(of: "(_:)", with: "")
            .replacingOccurrences(of: "()", with: "")
    }
    
    func trackPaidAdValue(
        _ adValue: AdValue,
        placementKey: String,
        format: String,
        adSource: String?,
        screenName: String
    ) {
        AnalyticsManager.shared.logAdPaidImpression(
            adUnitID: placementKey,
            adFormat: format,
            placement: placementKey,
            adSource: adSource,
            screenName: screenName,
            precisionRaw: adValue.precision.rawValue,
            value: adValue.value,
            currencyCode: adValue.currencyCode
        )
        adFlowLog("💰 PAID_IMPRESSION", "format=\(format) key='\(placementKey)' screen=\(screenName) value=\(adValue.value) \(adValue.currencyCode) src=\(adSource ?? "AdMob")")
    }
    
    private func attachPaidHandler(to interstitial: InterstitialAd, placementKey: String, screenName: String) {
        interstitial.paidEventHandler = { [weak self, weak interstitial] adValue in
            let source = interstitial?.responseInfo.loadedAdNetworkResponseInfo?.adSourceName
            self?.trackPaidAdValue(adValue, placementKey: placementKey, format: "interstitial", adSource: source, screenName: screenName)
        }
    }
    
    private func attachPaidHandler(to rewarded: RewardedAd, placementKey: String, screenName: String) {
        rewarded.paidEventHandler = { [weak self, weak rewarded] adValue in
            let source = rewarded?.responseInfo.loadedAdNetworkResponseInfo?.adSourceName
            self?.trackPaidAdValue(adValue, placementKey: placementKey, format: "rewarded", adSource: source, screenName: screenName)
        }
    }
    
    private func attachPaidHandler(to banner: BannerView, placementKey: String, owner: UIViewController?) {
        let screenName = Self.screenName(from: owner)
        banner.paidEventHandler = { [weak self, weak banner] adValue in
            let source = banner?.responseInfo?.loadedAdNetworkResponseInfo?.adSourceName
            let liveScreen = Self.screenName(from: banner?.rootViewController)
            let resolved = (liveScreen != "UnknownScreen") ? liveScreen : screenName
            self?.trackPaidAdValue(adValue, placementKey: placementKey, format: "banner", adSource: source, screenName: resolved)
        }
    }
    
    private func attachPaidHandler(to nativeAd: NativeAd, placementKey: String, owner: UIViewController?) {
        let screenName = Self.screenName(from: owner)
        nativeAd.paidEventHandler = { [weak self, weak nativeAd] adValue in
            let source = nativeAd?.responseInfo.loadedAdNetworkResponseInfo?.adSourceName
            let liveScreen = Self.screenName(from: nativeAd?.rootViewController)
            let resolved = (liveScreen != "UnknownScreen") ? liveScreen : screenName
            self?.trackPaidAdValue(adValue, placementKey: placementKey, format: "native", adSource: source, screenName: resolved)
        }
    }
    
    private func pruneExpiredAds() {
        let now = Date()
        
        interstitialOrder.removeAll { key in
            guard let item = interstitialAds[key] else { return true }
            let age = now.timeIntervalSince(item.loadedAt)
            if age >= adExpiryInterval {
                interstitialAds.removeValue(forKey: key)
                adFlowLog("🗑️ WASTED_EXPIRED", "format=Interstitial key='\(key)' requestedFrom=\(item.requestedScreen) age=\(Int(age))s neverShown=true")
                return true
            }
            return false
        }
        
        rewardedOrder.removeAll { key in
            guard let item = rewardedAds[key] else { return true }
            let age = now.timeIntervalSince(item.loadedAt)
            if age >= adExpiryInterval {
                rewardedAds.removeValue(forKey: key)
                adFlowLog("🗑️ WASTED_EXPIRED", "format=Rewarded key='\(key)' requestedFrom=\(item.requestedScreen) age=\(Int(age))s neverShown=true")
                return true
            }
            return false
        }
        
        bannerOrder.removeAll { key in
            guard let item = preloadedBanners[key] else { return true }
            let age = now.timeIntervalSince(item.loadedAt)
            if age >= adExpiryInterval {
                preloadedBanners.removeValue(forKey: key)
                adFlowLog("🗑️ WASTED_EXPIRED", "format=Banner(\(item.format)) key='\(key)' requestedFrom=\(item.requestedScreen) rescued=\(item.wasRescued) age=\(Int(age))s neverShown=true")
                return true
            }
            return false
        }
        
        nativeOrder.removeAll { key in
            guard let item = preloadedNativeAds[key] else { return true }
            let age = now.timeIntervalSince(item.loadedAt)
            if age >= adExpiryInterval {
                preloadedNativeAds.removeValue(forKey: key)
                adFlowLog("🗑️ WASTED_EXPIRED", "format=Native key='\(key)' requestedFrom=\(item.requestedScreen) rescued=\(item.wasRescued) age=\(Int(age))s neverShown=true")
                return true
            }
            return false
        }
    }
    
    var hasReadyInterstitial: Bool {
        pruneExpiredAds()
        return !interstitialAds.isEmpty
    }
    
    var hasAnyReadyRewardedAd: Bool {
        pruneExpiredAds()
        return !rewardedAds.isEmpty
    }
    
    var hasReadyNativeAd: Bool {
        pruneExpiredAds()
        return !preloadedNativeAds.isEmpty
    }
    
    var hasReadyAdaptiveBanner: Bool {
        pruneExpiredAds()
        return preloadedBanners.values.contains { $0.isReady && $0.format == .adaptive }
    }
    
    func isToggleEnabled(_ toggleKey: String) -> Bool {
        return RemoteConfig.remoteConfig().configValue(forKey: toggleKey).boolValue
    }
    
    // MARK: - SDK & Remote Config Initialization
    func initializeSDK() {
        guard GoogleMobileAdsConsentManager.shared.canRequestAds else { return }
        fetchRemoteConfig()
    }
    
    func fetchRemoteConfig(force: Bool = false, completion: (() -> Void)? = nil) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else {
                completion?()
                return
            }
            if !force,
               self.hasFetchedRemoteConfig,
               let lastFetch = self.lastRemoteConfigFetchAt,
               Date().timeIntervalSince(lastFetch) < self.remoteConfigSessionMinInterval {
                completion?()
                return
            }
            if let completion = completion {
                self.pendingRemoteConfigCompletions.append(completion)
            }
            
            if self.isFetchingRemoteConfig {
                return
            }
            self.isFetchingRemoteConfig = true
            
            let remoteConfig = RemoteConfig.remoteConfig()
            if !self.hasConfiguredRemoteConfigSettings {
                self.hasConfiguredRemoteConfigSettings = true
                let settings = RemoteConfigSettings()
                #if DEBUG
                settings.minimumFetchInterval = 0
                #else
                settings.minimumFetchInterval = 3600
                #endif
                remoteConfig.configSettings = settings
            }
            
            remoteConfig.fetchAndActivate { [weak self] status, error in
                DispatchQueue.main.async {
                    guard let self = self else { return }
                    self.isFetchingRemoteConfig = false
                    self.hasFetchedRemoteConfig = true
                    self.lastRemoteConfigFetchAt = Date()
                    
                    if let error = error {
                        print("⚠️ [AdManager] Remote Config fetch status=\(status.rawValue), error=\(error.localizedDescription)")
                    }
                    
                    let openId = (remoteConfig.configValue(forKey: "main_app_open_id").stringValue ?? "")
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    if Self.isValidAdUnitID(openId) {
                        self.appOpenId = openId
                    }
                    
                    let bannerId = (remoteConfig.configValue(forKey: "main_banner_id").stringValue ?? "")
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    if Self.isValidAdUnitID(bannerId) {
                        self.mainBannerId = bannerId
                    }
                    
                    let mainNativeId = (remoteConfig.configValue(forKey: "main_preload_native_id").stringValue ?? "")
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    let mainPreloadBannerId = (remoteConfig.configValue(forKey: "main_preload_banner_id").stringValue ?? "")
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    print("[AdManager] Remote Config loaded: appOpenId=\(self.appOpenId), mainNativeId=\(mainNativeId), mainBannerId=\(self.mainBannerId.isEmpty ? mainPreloadBannerId : self.mainBannerId)")
                    
                    self.preloadCommonAds()
                    NotificationCenter.default.post(name: AdManager.remoteConfigDidUpdateNotification, object: nil)
                    
                    let completions = self.pendingRemoteConfigCompletions
                    self.pendingRemoteConfigCompletions.removeAll()
                    completions.forEach { $0() }
                }
            }
        }
    }
    
    // MARK: - Preloading (Strictly avoiding wasted duplicate requests)
    func preloadCommonAds() {
        if PremiumManager.shared.isPremium || !GoogleMobileAdsConsentManager.shared.canRequestAds { return }
        
        let onboardingCompleted = UserDefaults.standard.bool(forKey: "onboarding_completed")
        if onboardingCompleted {
            // Only preload the immediate RootContainerVC bottom ad if not displayed yet;
            // Rewarded, Interstitial, and sub_native ads load on-demand in their own flows.
            let rc = RemoteConfig.remoteConfig()
            if !hasRootBottomNativeAdDisplayed && rc.configValue(forKey: "main_banner_show").boolValue {
                let mainNativeID = (rc.configValue(forKey: "main_preload_native_id").stringValue ?? "")
                let preloadBannerID = (rc.configValue(forKey: "main_preload_banner_id").stringValue ?? "")
                let fallbackBannerID = (rc.configValue(forKey: "main_banner_id").stringValue ?? "")
                
                if Self.isValidAdUnitID(mainNativeID) {
                    preloadNativeAd(placementIdKey: "main_preload_native_id", toggleKey: "main_banner_show")
                } else if Self.isValidAdUnitID(preloadBannerID) {
                    preloadBanner(placementIdKey: "main_preload_banner_id", toggleKey: "main_banner_show")
                } else if Self.isValidAdUnitID(fallbackBannerID) {
                    preloadBanner(placementIdKey: "main_banner_id", toggleKey: "main_banner_show")
                }
            }
        } else {
            // User is in Onboarding -> warm up ONLY common_banner_id for Onboarding1VC
            preloadBanner(placementIdKey: "common_banner_id", toggleKey: "common_banner_show")
        }
    }
    
    // MARK: - Interstitial Ads (Zero-Waste Pool + Cross-Reuse)
    
    func preloadInterstitial(placementIdKey: String, toggleKey: String, fallbackPlacementIdKey: String? = nil, fallbackPlacementIdKeys: [String] = [], originScreen: String = "Preload") {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            if PremiumManager.shared.isPremium || !GoogleMobileAdsConsentManager.shared.canRequestAds {
                self.drainInterstitialWaitersIfIdle()
                return
            }
            self.pruneExpiredAds()
            var chain: [String] = []
            if let single = fallbackPlacementIdKey, !single.isEmpty {
                chain.append(single)
            }
            for item in fallbackPlacementIdKeys where !item.isEmpty && !chain.contains(item) {
                chain.append(item)
            }
            self.interstitialToggleKeys[placementIdKey] = toggleKey
            if let firstFallback = chain.first {
                self.interstitialFallbackKeys[placementIdKey] = firstFallback
            }
            
            // Zero-Waste guard: do not send duplicate interstitial requests when one is ready or loading
            if self.interstitialAds[placementIdKey] != nil || self.loadingPlacements.contains(placementIdKey) {
                self.drainInterstitialWaitersIfIdle()
                return
            }
            if !self.interstitialAds.isEmpty || !self.loadingPlacements.isEmpty {
                self.drainInterstitialWaitersIfIdle()
                return
            }
            
            let rc = RemoteConfig.remoteConfig()
            let isEnabled = rc.configValue(forKey: toggleKey).boolValue
            let trimmedID = (rc.configValue(forKey: placementIdKey).stringValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            
            guard isEnabled else {
                self.adFlowLog("⏭️ SKIP_REQUEST", "format=Interstitial key='\(placementIdKey)' reason=toggle(\(toggleKey))=false")
                self.drainInterstitialWaitersIfIdle()
                return
            }
            
            guard Self.isValidAdUnitID(trimmedID) else {
                if let nextFallback = chain.first(where: { $0 != placementIdKey }) {
                    let remaining = Array(chain.drop(while: { $0 != nextFallback }).dropFirst())
                    self.adFlowLog("🔁 FALLBACK_LOAD", "format=Interstitial from='\(placementIdKey)' (emptyID) -> trying '\(nextFallback)'")
                    self.preloadInterstitial(placementIdKey: nextFallback, toggleKey: toggleKey, fallbackPlacementIdKeys: remaining, originScreen: originScreen)
                } else {
                    self.adFlowLog("⏭️ SKIP_REQUEST", "format=Interstitial key='\(placementIdKey)' reason=emptyAdUnitID")
                    self.drainInterstitialWaitersIfIdle()
                }
                return
            }
            
            self.loadingPlacements.insert(placementIdKey)
            self.inFlightInterstitialOrigins[placementIdKey] = (adUnitID: trimmedID, screen: originScreen)
            self.adFlowLog("📡 REQUEST", "format=Interstitial key='\(placementIdKey)' id='\(trimmedID)' origin=\(originScreen)")
            
            InterstitialAd.load(with: trimmedID, request: self.makeAdRequest()) { [weak self] ad, error in
                DispatchQueue.main.async {
                    guard let self = self else { return }
                    self.loadingPlacements.remove(placementIdKey)
                    let origin = self.inFlightInterstitialOrigins.removeValue(forKey: placementIdKey)
                    
                    if let error = error {
                        self.adFlowLog("❌ LOAD_FAIL", "format=Interstitial key='\(placementIdKey)' id='\(trimmedID)' error='\(error.localizedDescription)'")
                        if let nextFallback = chain.first(where: { $0 != placementIdKey }) {
                            let remaining = Array(chain.drop(while: { $0 != nextFallback }).dropFirst())
                            self.adFlowLog("🔁 FALLBACK_LOAD", "format=Interstitial from='\(placementIdKey)' (failed) -> trying '\(nextFallback)'")
                            self.preloadInterstitial(placementIdKey: nextFallback, toggleKey: toggleKey, fallbackPlacementIdKeys: remaining, originScreen: origin?.screen ?? originScreen)
                        } else {
                            self.drainInterstitialWaitersIfIdle()
                        }
                        return
                    }
                    guard let ad = ad, !PremiumManager.shared.isPremium else {
                        self.adFlowLog("🗑️ WASTED_CLEARED", "format=Interstitial key='\(placementIdKey)' reason=becamePremiumDuringLoad")
                        self.drainInterstitialWaitersIfIdle()
                        return
                    }
                    
                    self.interstitialAds[placementIdKey] = CachedInterstitial(
                        ad: ad,
                        loadedAt: Date(),
                        toggleKey: toggleKey,
                        adUnitID: origin?.adUnitID ?? trimmedID,
                        requestedScreen: origin?.screen ?? originScreen
                    )
                    self.interstitialOrder.removeAll { $0 == placementIdKey }
                    self.interstitialOrder.append(placementIdKey)
                    ad.fullScreenContentDelegate = self
                    self.attachPaidHandler(to: ad, placementKey: placementIdKey, screenName: "Preloaded")
                    self.adFlowLog("✅ LOADED_&_POOLED", "format=Interstitial key='\(placementIdKey)' id='\(trimmedID)' origin=\(origin?.screen ?? originScreen)")
                    self.drainInterstitialWaitersIfIdle()
                }
            }
        }
    }
    
    private func drainInterstitialWaitersIfIdle() {
        guard loadingPlacements.isEmpty, !pendingInterstitialLoadWaiters.isEmpty else { return }
        let waiters = pendingInterstitialLoadWaiters
        pendingInterstitialLoadWaiters.removeAll()
        let hasAd = !interstitialAds.isEmpty
        waiters.forEach { $0(hasAd) }
    }
    
    func showActionInterstitial(
        placementIdKey: String,
        toggleKey: String,
        fallbackIDKeys: [String] = ["common_inter_id", "sub_inter_id"],
        respectCooldown: Bool = true,
        cooldownSeconds: TimeInterval? = nil,
        from vc: UIViewController,
        action: String = #function,
        completion: @escaping () -> Void
    ) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else {
                completion()
                return
            }
            let targetScreen = Self.screenName(from: vc)
            let actionName = Self.cleanActionName(action)
            if PremiumManager.shared.isPremium || !GoogleMobileAdsConsentManager.shared.canRequestAds {
                completion()
                return
            }
            
            let rc = RemoteConfig.remoteConfig()
            guard rc.configValue(forKey: toggleKey).boolValue else {
                self.adFlowLog("⏭️ SKIP_SHOW", "format=Interstitial key='\(placementIdKey)' toggle(\(toggleKey))=false screen=\(targetScreen).\(actionName)")
                completion()
                return
            }
            
            self.pruneExpiredAds()
            let cooldown = cooldownSeconds ?? self.defaultOpportunisticInterstitialCooldown
            if respectCooldown, let lastShown = self.lastFullScreenAdShownAt {
                let elapsed = Date().timeIntervalSince(lastShown)
                if elapsed < cooldown {
                    self.adFlowLog("⏱️ COOLDOWN_SKIP", "format=Interstitial key='\(placementIdKey)' screen=\(targetScreen).\(actionName) elapsed=\(String(format: "%.1f", elapsed))s/\(Int(cooldown))s")
                    completion()
                    return
                }
            }
            
            guard self.canPresentFullScreen(from: vc) else {
                self.adFlowLog("⚠️ SHOW_BLOCKED", "format=Interstitial key='\(placementIdKey)' screen=\(targetScreen).\(actionName) reason=cannotPresentOrInactiveTab")
                completion()
                return
            }
            
            for candidateKey in [placementIdKey] + fallbackIDKeys {
                if self.interstitialAds[candidateKey] != nil {
                    self.presentInterstitial(forKey: candidateKey, requestedAsKey: placementIdKey, trigger: "action(\(targetScreen).\(actionName))", from: vc, completion: completion)
                    return
                }
            }
            
            if let anyKey = self.pickInterstitialKey(preferredKey: nil) {
                self.presentInterstitial(forKey: anyKey, requestedAsKey: placementIdKey, trigger: "zeroWasteCrossKey(\(targetScreen).\(actionName))", from: vc, completion: completion)
            } else {
                self.adFlowLog("ℹ️ POOL_MISS", "format=Interstitial requested='\(placementIdKey)' screen=\(targetScreen).\(actionName) -> preloading for next time")
                self.preloadInterstitial(placementIdKey: placementIdKey, toggleKey: toggleKey, fallbackPlacementIdKey: fallbackIDKeys.first, originScreen: targetScreen)
                completion()
            }
        }
    }
    
    func showAnyReadyInterstitialThen(from vc: UIViewController, action: String = #function, completion: @escaping () -> Void) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else {
                completion()
                return
            }
            let targetScreen = Self.screenName(from: vc)
            let actionName = Self.cleanActionName(action)
            if PremiumManager.shared.isPremium || !GoogleMobileAdsConsentManager.shared.canRequestAds {
                completion()
                return
            }
            
            self.pruneExpiredAds()
            guard !self.interstitialAds.isEmpty else {
                completion()
                return
            }
            
            if let lastShown = self.lastFullScreenAdShownAt {
                let elapsed = Date().timeIntervalSince(lastShown)
                if elapsed < self.defaultOpportunisticInterstitialCooldown {
                    self.adFlowLog("⏱️ COOLDOWN_SKIP", "format=Interstitial screen=\(targetScreen).\(actionName) elapsed=\(String(format: "%.1f", elapsed))s/\(Int(self.defaultOpportunisticInterstitialCooldown))s")
                    completion()
                    return
                }
            }
            
            guard self.canPresentFullScreen(from: vc),
                  let key = self.pickInterstitialKey(preferredKey: nil) else {
                completion()
                return
            }
            
            self.presentInterstitial(forKey: key, requestedAsKey: nil, trigger: "zeroWasteAction(\(targetScreen).\(actionName))", from: vc, completion: completion)
        }
    }
    
    private func pickInterstitialKey(preferredKey: String?) -> String? {
        if let preferredKey = preferredKey, interstitialAds[preferredKey] != nil {
            return preferredKey
        }
        for key in interstitialOrder where interstitialAds[key] != nil {
            return key
        }
        return interstitialAds.keys.first
    }
    
    private func presentInterstitial(forKey key: String, requestedAsKey: String?, trigger: String, from vc: UIViewController, completion: @escaping () -> Void) {
        guard let cached = interstitialAds[key], let presenter = topMostPresenter(from: vc) else {
            completion()
            return
        }
        let targetScreen = Self.screenName(from: presenter)
        do {
            try cached.ad.canPresent(from: presenter)
        } catch {
            adFlowLog("⚠️ CAN_PRESENT_FAIL", "format=Interstitial key='\(key)' screen=\(targetScreen) error='\(error.localizedDescription)' (kept in pool)")
            completion()
            return
        }
        
        interstitialAds.removeValue(forKey: key)
        interstitialOrder.removeAll { $0 == key }
        
        isPresentingFullScreenAd = true
        lastFullScreenAdShownAt = Date()
        lastPresentedInterstitial = (placementKey: key, toggleKey: cached.toggleKey, screen: targetScreen)
        cached.ad.fullScreenContentDelegate = self
        attachPaidHandler(to: cached.ad, placementKey: key, screenName: targetScreen)
        
        let age = Int(Date().timeIntervalSince(cached.loadedAt))
        let isCrossReuse = (requestedAsKey == nil || requestedAsKey != key)
        let stage = isCrossReuse ? "♻️👀 GET_&_SHOW_REUSED" : "🎯👀 GET_&_SHOW"
        adFlowLog(stage, "format=Interstitial pooledKey='\(key)' id='\(cached.adUnitID)' requestedAs='\(requestedAsKey ?? "ANY")' origin=\(cached.requestedScreen) ageInPool=\(age)s -> SHOWN_ON=\(targetScreen) trigger=\(trigger)")
        
        onInterstitialDismissed = completion
        cached.ad.present(from: presenter)
    }
    
    // MARK: - Rewarded Ads (Zero-Waste Pool + In-Flight Rescue)
    
    func preloadRewardedAd(placementIdKey: String = "sub_reward_id", toggleKey: String? = nil, originScreen: String = "Preload") {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            if PremiumManager.shared.isPremium || !GoogleMobileAdsConsentManager.shared.canRequestAds {
                self.drainRewardedWaitersIfIdle()
                return
            }
            self.pruneExpiredAds()
            if let toggleKey = toggleKey {
                self.rewardedToggleKeys[placementIdKey] = toggleKey
            }
            
            if self.rewardedAds[placementIdKey] != nil || self.loadingRewardPlacements.contains(placementIdKey) {
                self.drainRewardedWaitersIfIdle()
                return
            }
            if !self.rewardedAds.isEmpty || !self.loadingRewardPlacements.isEmpty {
                self.drainRewardedWaitersIfIdle()
                return
            }
            
            let rc = RemoteConfig.remoteConfig()
            if let toggleKey = toggleKey, !rc.configValue(forKey: toggleKey).boolValue {
                self.adFlowLog("⏭️ SKIP_REQUEST", "format=Rewarded key='\(placementIdKey)' reason=toggle(\(toggleKey))=false")
                self.drainRewardedWaitersIfIdle()
                return
            }
            
            let trimmedID = (rc.configValue(forKey: placementIdKey).stringValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard Self.isValidAdUnitID(trimmedID) else {
                self.adFlowLog("⏭️ SKIP_REQUEST", "format=Rewarded key='\(placementIdKey)' reason=emptyAdUnitID")
                self.drainRewardedWaitersIfIdle()
                return
            }
            
            self.loadingRewardPlacements.insert(placementIdKey)
            self.inFlightRewardedOrigins[placementIdKey] = (adUnitID: trimmedID, screen: originScreen)
            self.adFlowLog("📡 REQUEST", "format=Rewarded key='\(placementIdKey)' id='\(trimmedID)' origin=\(originScreen)")
            
            RewardedAd.load(with: trimmedID, request: self.makeAdRequest()) { [weak self] ad, error in
                DispatchQueue.main.async {
                    guard let self = self else { return }
                    self.loadingRewardPlacements.remove(placementIdKey)
                    let origin = self.inFlightRewardedOrigins.removeValue(forKey: placementIdKey)
                    
                    if let error = error {
                        self.adFlowLog("❌ LOAD_FAIL", "format=Rewarded key='\(placementIdKey)' id='\(trimmedID)' error='\(error.localizedDescription)'")
                        NotificationCenter.default.post(name: AdManager.rewardedAdDidFailNotification, object: nil)
                        self.drainRewardedWaitersIfIdle()
                        return
                    }
                    guard let ad = ad, !PremiumManager.shared.isPremium else {
                        self.adFlowLog("🗑️ WASTED_CLEARED", "format=Rewarded key='\(placementIdKey)' reason=becamePremiumDuringLoad")
                        self.drainRewardedWaitersIfIdle()
                        return
                    }
                    self.rewardedAds[placementIdKey] = CachedRewarded(
                        ad: ad,
                        loadedAt: Date(),
                        toggleKey: toggleKey,
                        adUnitID: origin?.adUnitID ?? trimmedID,
                        requestedScreen: origin?.screen ?? originScreen
                    )
                    self.rewardedOrder.removeAll { $0 == placementIdKey }
                    self.rewardedOrder.append(placementIdKey)
                    ad.fullScreenContentDelegate = self
                    self.attachPaidHandler(to: ad, placementKey: placementIdKey, screenName: "Preloaded")
                    self.adFlowLog("✅ LOADED_&_POOLED", "format=Rewarded key='\(placementIdKey)' id='\(trimmedID)' origin=\(origin?.screen ?? originScreen)")
                    NotificationCenter.default.post(name: AdManager.rewardedAdDidLoadNotification, object: nil)
                    self.drainRewardedWaitersIfIdle()
                }
            }
        }
    }
    
    private func drainRewardedWaitersIfIdle() {
        guard loadingRewardPlacements.isEmpty, !pendingRewardedLoadWaiters.isEmpty else { return }
        let waiters = pendingRewardedLoadWaiters
        pendingRewardedLoadWaiters.removeAll()
        let hasAd = !rewardedAds.isEmpty
        waiters.forEach { $0(hasAd) }
    }
    
    func loadAndShowRewardedAd(
        placementIdKey: String = "sub_reward_id",
        toggleKey: String? = nil,
        from vc: UIViewController,
        action: String = #function,
        shouldPresent: @escaping () -> Bool,
        onNeedWait: @escaping () -> Void,
        onReadyToDismissPrompt: @escaping (@escaping () -> Void) -> Void,
        onLoadFailed: @escaping () -> Void,
        onReward: @escaping () -> Void,
        onClosedWithoutReward: (() -> Void)? = nil
    ) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else {
                onLoadFailed()
                return
            }
            let targetScreen = Self.screenName(from: vc)
            if PremiumManager.shared.isPremium {
                onReadyToDismissPrompt { onReward() }
                return
            }
            guard GoogleMobileAdsConsentManager.shared.canRequestAds else {
                onLoadFailed()
                return
            }
            if let toggleKey = toggleKey, !self.isToggleEnabled(toggleKey) {
                onLoadFailed()
                return
            }
            
            if self.hasAnyReadyRewardedAd {
                onReadyToDismissPrompt { [weak self, weak vc] in
                    guard let self = self, let vc = vc else { return }
                    self.showRewardedIfAvailable(
                        placementIdKey: placementIdKey,
                        toggleKey: toggleKey,
                        from: vc,
                        action: action,
                        onReward: onReward,
                        onUnavailableOrClosedWithoutReward: onClosedWithoutReward
                    )
                }
                return
            }
            
            onNeedWait()
            self.pendingRewardedLoadWaiters.append { [weak self, weak vc] loaded in
                guard let self = self else { return }
                guard shouldPresent() else {
                    if loaded {
                        self.adFlowLog("🛟 RESCUED (AVOIDED_WASTE)", "format=Rewarded key='\(placementIdKey)' origin=OnClick(\(targetScreen)) -> savedToPoolAfterCancel")
                    }
                    return
                }
                guard loaded else {
                    onLoadFailed()
                    return
                }
                onReadyToDismissPrompt { [weak self, weak vc] in
                    guard let self = self, let vc = vc else { return }
                    self.showRewardedIfAvailable(
                        placementIdKey: placementIdKey,
                        toggleKey: toggleKey,
                        from: vc,
                        action: action,
                        onReward: onReward,
                        onUnavailableOrClosedWithoutReward: onClosedWithoutReward
                    )
                }
            }
            self.preloadRewardedAd(placementIdKey: placementIdKey, toggleKey: toggleKey, originScreen: "OnClick(\(targetScreen))")
        }
    }
    
    func showRewardedIfAvailable(
        placementIdKey: String? = "sub_reward_id",
        toggleKey: String? = nil,
        from vc: UIViewController,
        action: String = #function,
        onReward: @escaping () -> Void,
        onUnavailableOrClosedWithoutReward: (() -> Void)? = nil
    ) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else {
                onUnavailableOrClosedWithoutReward?()
                return
            }
            let targetScreen = Self.screenName(from: vc)
            let actionName = Self.cleanActionName(action)
            if PremiumManager.shared.isPremium {
                onReward()
                return
            }
            guard GoogleMobileAdsConsentManager.shared.canRequestAds, self.canPresentFullScreen(from: vc) else {
                self.adFlowLog("⚠️ SHOW_BLOCKED", "format=Rewarded key='\(placementIdKey ?? "ANY")' screen=\(targetScreen).\(actionName) reason=consentOrCannotPresent")
                onUnavailableOrClosedWithoutReward?()
                return
            }
            
            if let toggleKey = toggleKey, !RemoteConfig.remoteConfig().configValue(forKey: toggleKey).boolValue {
                self.adFlowLog("⏭️ SKIP_SHOW", "format=Rewarded key='\(placementIdKey ?? "ANY")' screen=\(targetScreen).\(actionName) reason=toggle(\(toggleKey))=false")
                onUnavailableOrClosedWithoutReward?()
                return
            }
            
            self.pruneExpiredAds()
            
            let key: String? = {
                if let placementIdKey = placementIdKey, self.rewardedAds[placementIdKey] != nil {
                    return placementIdKey
                }
                return self.rewardedOrder.first { self.rewardedAds[$0] != nil } ?? self.rewardedAds.keys.first
            }()
            
            guard let chosenKey = key, let cached = self.rewardedAds[chosenKey], let presenter = self.topMostPresenter(from: vc) else {
                self.adFlowLog("ℹ️ POOL_MISS", "format=Rewarded requested='\(placementIdKey ?? "ANY")' screen=\(targetScreen).\(actionName) reason=noneReadyInPool")
                onUnavailableOrClosedWithoutReward?()
                return
            }
            
            do {
                try cached.ad.canPresent(from: presenter)
            } catch {
                self.adFlowLog("⚠️ CAN_PRESENT_FAIL", "format=Rewarded key='\(chosenKey)' screen=\(targetScreen).\(actionName) error='\(error.localizedDescription)' (kept in pool)")
                onUnavailableOrClosedWithoutReward?()
                return
            }
            
            self.rewardedAds.removeValue(forKey: chosenKey)
            self.rewardedOrder.removeAll { $0 == chosenKey }
            
            self.isPresentingFullScreenAd = true
            self.lastFullScreenAdShownAt = Date()
            self.lastPresentedRewarded = (placementKey: chosenKey, toggleKey: cached.toggleKey, screen: targetScreen)
            self.didEarnCurrentReward = false
            self.activeRewardedOnEarned = onReward
            self.activeRewardedOnClosedWithoutReward = onUnavailableOrClosedWithoutReward
            
            cached.ad.fullScreenContentDelegate = self
            self.attachPaidHandler(to: cached.ad, placementKey: chosenKey, screenName: targetScreen)
            
            let stage = (placementIdKey == nil || placementIdKey != chosenKey) ? "♻️👀 GET_&_SHOW_REUSED" : "🎯👀 GET_&_SHOW"
            self.adFlowLog(stage, "format=Rewarded pooledKey='\(chosenKey)' id='\(cached.adUnitID)' requestedAs='\(placementIdKey ?? "ANY")' origin=\(cached.requestedScreen) -> SHOWN_ON=\(targetScreen) trigger=\(targetScreen).\(actionName)")
            
            cached.ad.present(from: presenter) { [weak self] in
                self?.didEarnCurrentReward = true
                self?.adFlowLog("🎁 REWARD_EARNED", "format=Rewarded key='\(chosenKey)' screen=\(targetScreen)")
            }
        }
    }
    
    // MARK: - Banner Ads (Shared Pool, Cross-Reuse & In-Flight Rescue)
    
    func preloadBanner(placementIdKey: String, toggleKey: String, format: BannerPlacementFormat = .adaptive, owner: UIViewController? = nil) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            if PremiumManager.shared.isPremium || !GoogleMobileAdsConsentManager.shared.canRequestAds { return }
            self.pruneExpiredAds()
            self.placementToggleKeys[placementIdKey] = toggleKey
            
            guard self.preloadedBanners[placementIdKey] == nil, self.loadingBannerViews[placementIdKey] == nil else { return }
            if self.preloadedBanners.values.contains(where: { $0.isReady && $0.format == format }) || self.loadingBannerFormats.values.contains(format) { return }
            
            let rc = RemoteConfig.remoteConfig()
            let isEnabled = rc.configValue(forKey: toggleKey).boolValue
            let trimmedID = (rc.configValue(forKey: placementIdKey).stringValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            
            guard isEnabled, Self.isValidAdUnitID(trimmedID) else {
                self.adFlowLog("⏭️ SKIP_REQUEST", "format=Banner(\(format)) key='\(placementIdKey)' reason=\(isEnabled ? "emptyID" : "toggle(\(toggleKey))=false")")
                return
            }
            
            guard let rootVC = owner ?? Self.fallbackRootViewController() else {
                // Defer preload until a window root VC exists so AdMob never rejects nil rootViewController
                return
            }
            
            let width = rootVC.view.frame.size.width > 0 ? rootVC.view.frame.size.width : UIScreen.main.bounds.width
            let adSize = self.resolveAdSize(format: format, width: width)
            let adView = BannerView(adSize: adSize)
            adView.adUnitID = trimmedID
            adView.rootViewController = rootVC
            adView.delegate = self
            adView.translatesAutoresizingMaskIntoConstraints = false
            
            self.loadingBannerViews[placementIdKey] = adView
            self.loadingBannerFormats[placementIdKey] = format
            self.loadingBannerOrigins[placementIdKey] = (adUnitID: trimmedID, screen: owner.map { Self.screenName(from: $0) } ?? "Preload")
            self.adFlowLog("📡 REQUEST", "format=Banner(\(format)) key='\(placementIdKey)' id='\(trimmedID)' origin=Preload")
            adView.load(self.makeAdRequest())
        }
    }
    
    func getPreloadedBanner(placementIdKey: String, for vc: UIViewController, format: BannerPlacementFormat = .adaptive) -> (banner: BannerView, isReady: Bool)? {
        guard let banner = consumeAnyReadyBanner(preferredKey: placementIdKey, format: format, for: vc) else {
            return nil
        }
        return (banner, true)
    }
    
    func consumeAnyReadyBanner(preferredKey: String? = nil, format: BannerPlacementFormat = .adaptive, for vc: UIViewController) -> BannerView? {
        if PremiumManager.shared.isPremium || !GoogleMobileAdsConsentManager.shared.canRequestAds { return nil }
        pruneExpiredAds()
        
        let chosenKey: String? = {
            if let preferredKey = preferredKey,
               let cached = preloadedBanners[preferredKey],
               cached.isReady,
               cached.format == format {
                return preferredKey
            }
            for key in bannerOrder {
                if let cached = preloadedBanners[key], cached.isReady, cached.format == format {
                    return key
                }
            }
            return preloadedBanners.first(where: { $0.value.isReady && $0.value.format == format })?.key
        }()
        
        guard let key = chosenKey, let cached = preloadedBanners.removeValue(forKey: key) else {
            return nil
        }
        bannerOrder.removeAll { $0 == key }
        cached.banner.removeFromSuperview()
        cached.banner.rootViewController = vc
        attachPaidHandler(to: cached.banner, placementKey: key, owner: vc)
        
        let targetScreen = Self.screenName(from: vc)
        let isReusedOther = cached.wasRescued || (preferredKey != nil && preferredKey != key) || preferredKey == nil
        let stage = isReusedOther ? "♻️ GET_REUSED_AD" : "🎯 GET_EXACT"
        adFlowLog(stage, "format=Banner(\(format)) gotKey='\(key)' id='\(cached.adUnitID)' requestedAs='\(preferredKey ?? "ANY")' origin=\(cached.requestedScreen) rescued=\(cached.wasRescued) -> deliveredTo=\(targetScreen)")
        return cached.banner
    }
    
    func requestOrReuseBanner(
        placementIdKey: String,
        toggleKey: String,
        fallbackPlacementIdKeys: [String] = [],
        format: BannerPlacementFormat = .adaptive,
        width: CGFloat,
        owner: UIViewController,
        onReceive: @escaping (BannerView) -> Void,
        onFail: @escaping () -> Void
    ) {
        DispatchQueue.main.async { [weak self, weak owner] in
            guard let self = self, let owner = owner else {
                onFail()
                return
            }
            let requesterScreen = Self.screenName(from: owner)
            if PremiumManager.shared.isPremium || !GoogleMobileAdsConsentManager.shared.canRequestAds {
                onFail()
                return
            }
            
            let rc = RemoteConfig.remoteConfig()
            guard rc.configValue(forKey: toggleKey).boolValue else {
                self.adFlowLog("⏭️ SKIP_REQUEST", "format=Banner(\(format)) key='\(placementIdKey)' screen=\(requesterScreen) reason=toggle(\(toggleKey))=false")
                onFail()
                return
            }
            
            // 1. Reuse exact placement OR any compatible unused/rescued banner waiting in the pool
            if let pooled = self.consumeAnyReadyBanner(preferredKey: placementIdKey, format: format, for: owner) {
                onReceive(pooled)
                return
            }
            
            // 2. Attach to existing in-flight load if one is already running for this key & format
            if let existingBanner = self.loadingBannerViews[placementIdKey], self.loadingBannerFormats[placementIdKey] == format {
                existingBanner.rootViewController = owner
                self.attachPaidHandler(to: existingBanner, placementKey: placementIdKey, owner: owner)
                self.pendingBannerRequests[placementIdKey] = PendingBannerRequest(
                    owner: owner,
                    format: format,
                    screenName: requesterScreen,
                    onReceive: onReceive,
                    onFail: onFail
                )
                self.adFlowLog("🔗 ATTACH_INFLIGHT", "format=Banner(\(format)) key='\(placementIdKey)' screen=\(requesterScreen)")
                return
            }
            
            let adUnitID = self.resolveAdUnitID(primaryKey: placementIdKey, fallbackKeys: fallbackPlacementIdKeys)
            guard !adUnitID.isEmpty else {
                self.adFlowLog("⏭️ SKIP_REQUEST", "format=Banner(\(format)) key='\(placementIdKey)' screen=\(requesterScreen) reason=emptyID")
                onFail()
                return
            }
            
            self.placementToggleKeys[placementIdKey] = toggleKey
            let adSize = self.resolveAdSize(format: format, width: width)
            let banner = BannerView(adSize: adSize)
            banner.adUnitID = adUnitID
            banner.rootViewController = owner
            banner.delegate = self
            banner.translatesAutoresizingMaskIntoConstraints = false
            self.attachPaidHandler(to: banner, placementKey: placementIdKey, owner: owner)
            
            self.loadingBannerViews[placementIdKey] = banner
            self.loadingBannerFormats[placementIdKey] = format
            self.loadingBannerOrigins[placementIdKey] = (adUnitID: adUnitID, screen: requesterScreen)
            self.pendingBannerRequests[placementIdKey] = PendingBannerRequest(
                owner: owner,
                format: format,
                screenName: requesterScreen,
                onReceive: onReceive,
                onFail: onFail
            )
            self.adFlowLog("📡 REQUEST", "format=Banner(\(format)) key='\(placementIdKey)' id='\(adUnitID)' screen=\(requesterScreen)")
            banner.load(self.makeAdRequest())
        }
    }
    
    private func resolveAdSize(format: BannerPlacementFormat, width: CGFloat) -> AdSize {
        switch format {
        case .mediumRectangle:
            return AdSizeMediumRectangle
        case .adaptive:
            let safeWidth = width > 0 ? width : UIScreen.main.bounds.width
            return currentOrientationAnchoredAdaptiveBanner(width: safeWidth)
        }
    }
    
    // MARK: - Native Ads (Shared Pool, Cross-Reuse & In-Flight Rescue)
    
    func preloadNativeAd(placementIdKey: String, toggleKey: String, fallbackPlacementIdKeys: [String] = []) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            if PremiumManager.shared.isPremium || !GoogleMobileAdsConsentManager.shared.canRequestAds { return }
            self.pruneExpiredAds()
            self.placementToggleKeys[placementIdKey] = toggleKey
            
            guard self.preloadedNativeAds[placementIdKey] == nil, self.nativeAdLoaders[placementIdKey] == nil else { return }
            if !self.preloadedNativeAds.isEmpty || !self.nativeAdLoaders.isEmpty { return }
            
            let rc = RemoteConfig.remoteConfig()
            let isEnabled = rc.configValue(forKey: toggleKey).boolValue
            let adUnitID = self.resolveAdUnitID(primaryKey: placementIdKey, fallbackKeys: fallbackPlacementIdKeys)
            
            guard isEnabled, !adUnitID.isEmpty else {
                self.adFlowLog("⏭️ SKIP_REQUEST", "format=Native key='\(placementIdKey)' reason=\(isEnabled ? "emptyID" : "toggle(\(toggleKey))=false")")
                return
            }
            
            let loader = AdLoader(
                adUnitID: adUnitID,
                rootViewController: nil,
                adTypes: [.native],
                options: nil
            )
            loader.delegate = self
            self.nativeAdLoaders[placementIdKey] = loader
            self.loadingNativeOrigins[placementIdKey] = (placementIdKey: placementIdKey, adUnitID: adUnitID, screen: "Preload")
            self.adFlowLog("📡 REQUEST", "format=Native key='\(placementIdKey)' id='\(adUnitID)' origin=Preload")
            loader.load(self.makeAdRequest())
        }
    }
    
    func getPreloadedNativeAd(placementIdKey: String) -> NativeAd? {
        return consumeAnyReadyNativeAd(preferredKey: placementIdKey, for: nil)
    }
    
    func consumeAnyReadyNativeAd(preferredKey: String? = nil, for rootVC: UIViewController?) -> NativeAd? {
        if PremiumManager.shared.isPremium || !GoogleMobileAdsConsentManager.shared.canRequestAds { return nil }
        pruneExpiredAds()
        
        let chosenKey: String? = {
            if let preferredKey = preferredKey, preloadedNativeAds[preferredKey] != nil {
                return preferredKey
            }
            return nativeOrder.first(where: { preloadedNativeAds[$0] != nil }) ?? preloadedNativeAds.keys.first
        }()
        
        guard let key = chosenKey, let cached = preloadedNativeAds.removeValue(forKey: key) else {
            return nil
        }
        nativeOrder.removeAll { $0 == key }
        if let rootVC = rootVC {
            cached.ad.rootViewController = rootVC
        }
        attachPaidHandler(to: cached.ad, placementKey: key, owner: rootVC)
        
        let targetScreen = Self.screenName(from: rootVC)
        let isReusedOther = cached.wasRescued || (preferredKey != nil && preferredKey != key) || preferredKey == nil
        let stage = isReusedOther ? "♻️ GET_REUSED_AD" : "🎯 GET_EXACT"
        adFlowLog(stage, "format=Native gotKey='\(key)' id='\(cached.adUnitID)' requestedAs='\(preferredKey ?? "ANY")' origin=\(cached.requestedScreen) rescued=\(cached.wasRescued) -> deliveredTo=\(targetScreen)")
        return cached.ad
    }
    
    func rescueNativeAd(_ nativeAd: NativeAd, placementIdKey: String, originScreen: String) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self, !PremiumManager.shared.isPremium else { return }
            let unitID = nativeAd.responseInfo.loadedAdNetworkResponseInfo?.adUnitMapping["adUnit"] as? String ?? placementIdKey
            let saveKey = self.preloadedNativeAds[placementIdKey] == nil ? placementIdKey : "\(placementIdKey)_\(UUID().uuidString.prefix(6))"
            self.attachPaidHandler(to: nativeAd, placementKey: placementIdKey, owner: nil)
            self.preloadedNativeAds[saveKey] = CachedNative(
                ad: nativeAd,
                loadedAt: Date(),
                adUnitID: unitID,
                requestedScreen: originScreen,
                wasRescued: true
            )
            self.nativeOrder.removeAll { $0 == saveKey }
            self.nativeOrder.append(saveKey)
            self.adFlowLog("🛟 RESCUED (AVOIDED_WASTE)", "format=Native key='\(saveKey)' originScreen=\(originScreen) -> savedToPool")
            NotificationCenter.default.post(name: AdManager.rescuedAdDidBecomeAvailableNotification, object: nil)
        }
    }
    
    func requestOrReuseNativeAd(
        placementIdKey: String,
        toggleKey: String,
        fallbackPlacementIdKeys: [String] = [],
        requestKey: String? = nil,
        forceFresh: Bool = false,
        owner: UIViewController,
        onReceive: @escaping (NativeAd) -> Void,
        onFail: @escaping () -> Void
    ) {
        DispatchQueue.main.async { [weak self, weak owner] in
            guard let self = self, let owner = owner else {
                onFail()
                return
            }
            let effectiveRequestKey = requestKey ?? placementIdKey
            let requesterScreen = Self.screenName(from: owner)
            if PremiumManager.shared.isPremium || !GoogleMobileAdsConsentManager.shared.canRequestAds {
                onFail()
                return
            }
            
            let rc = RemoteConfig.remoteConfig()
            guard rc.configValue(forKey: toggleKey).boolValue else {
                self.adFlowLog("⏭️ SKIP_REQUEST", "format=Native key='\(placementIdKey)' screen=\(requesterScreen) reason=toggle(\(toggleKey))=false")
                onFail()
                return
            }
            
            // 1. Reuse exact placement OR any rescued/preloaded NativeAd sitting idle in pool
            if !forceFresh, let pooled = self.consumeAnyReadyNativeAd(preferredKey: placementIdKey, for: owner) {
                onReceive(pooled)
                return
            }
            
            let adUnitID = self.resolveAdUnitID(primaryKey: placementIdKey, fallbackKeys: fallbackPlacementIdKeys)
            
            // 2. Attach to existing in-flight AdLoader (either exact requestKey or an unattached preload with same key/adUnitID)
            if self.nativeAdLoaders[effectiveRequestKey] != nil {
                self.pendingNativeRequests[effectiveRequestKey] = PendingNativeRequest(
                    owner: owner,
                    placementIdKey: placementIdKey,
                    screenName: requesterScreen,
                    onReceive: onReceive,
                    onFail: onFail
                )
                self.adFlowLog("🔗 ATTACH_INFLIGHT", "format=Native key='\(effectiveRequestKey)' screen=\(requesterScreen)")
                return
            }
            if let unattachedKey = self.nativeAdLoaders.keys.first(where: { loaderKey in
                guard self.pendingNativeRequests[loaderKey] == nil else { return false }
                let origin = self.loadingNativeOrigins[loaderKey]
                return loaderKey == placementIdKey || origin?.placementIdKey == placementIdKey || (!adUnitID.isEmpty && origin?.adUnitID == adUnitID)
            }), let existingLoader = self.nativeAdLoaders.removeValue(forKey: unattachedKey) {
                let existingOrigin = self.loadingNativeOrigins.removeValue(forKey: unattachedKey)
                self.nativeAdLoaders[effectiveRequestKey] = existingLoader
                self.loadingNativeOrigins[effectiveRequestKey] = existingOrigin
                self.pendingNativeRequests[effectiveRequestKey] = PendingNativeRequest(
                    owner: owner,
                    placementIdKey: placementIdKey,
                    screenName: requesterScreen,
                    onReceive: onReceive,
                    onFail: onFail
                )
                self.adFlowLog("🔗 ATTACH_INFLIGHT", "format=Native key='\(effectiveRequestKey)' fromPreload='\(unattachedKey)' screen=\(requesterScreen)")
                return
            }
            
            guard !adUnitID.isEmpty else {
                self.adFlowLog("⏭️ SKIP_REQUEST", "format=Native key='\(placementIdKey)' screen=\(requesterScreen) reason=emptyID")
                onFail()
                return
            }
            
            self.placementToggleKeys[placementIdKey] = toggleKey
            let loader = AdLoader(
                adUnitID: adUnitID,
                rootViewController: owner,
                adTypes: [.native],
                options: nil
            )
            loader.delegate = self
            self.nativeAdLoaders[effectiveRequestKey] = loader
            self.loadingNativeOrigins[effectiveRequestKey] = (placementIdKey: placementIdKey, adUnitID: adUnitID, screen: requesterScreen)
            self.pendingNativeRequests[effectiveRequestKey] = PendingNativeRequest(
                owner: owner,
                placementIdKey: placementIdKey,
                screenName: requesterScreen,
                onReceive: onReceive,
                onFail: onFail
            )
            self.adFlowLog("📡 REQUEST", "format=Native key='\(placementIdKey)' req='\(effectiveRequestKey)' id='\(adUnitID)' screen=\(requesterScreen)")
            loader.load(self.makeAdRequest())
        }
    }
    
    // MARK: - BannerViewDelegate
    
    func bannerViewDidReceiveAd(_ bannerView: BannerView) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            guard let key = self.loadingBannerViews.first(where: { $0.value === bannerView })?.key else { return }
            
            self.loadingBannerViews.removeValue(forKey: key)
            let format = self.loadingBannerFormats.removeValue(forKey: key) ?? .adaptive
            let origin = self.loadingBannerOrigins.removeValue(forKey: key)
            let pending = self.pendingBannerRequests.removeValue(forKey: key)
            
            if PremiumManager.shared.isPremium {
                self.adFlowLog("🗑️ WASTED_CLEARED", "format=Banner(\(format)) key='\(key)' reason=becamePremiumDuringLoad")
                return
            }
            
            let adUnitID = origin?.adUnitID ?? (bannerView.adUnitID ?? "")
            let originScreen = pending?.screenName ?? origin?.screen ?? "Preload"
            
            if let pending = pending, let owner = pending.owner, Self.isViewControllerActive(owner) {
                let liveScreen = Self.screenName(from: owner)
                bannerView.rootViewController = owner
                self.attachPaidHandler(to: bannerView, placementKey: key, owner: owner)
                self.adFlowLog("✅ LOADED_&_DELIVERED", "format=Banner(\(format)) key='\(key)' id='\(adUnitID)' -> liveScreen=\(liveScreen)")
                pending.onReceive(bannerView)
            } else {
                // Zero-Waste Rescue: requester left before banner arrived -> rescue into shared pool!
                let wasPreload = (pending == nil)
                let stage = wasPreload ? "✅ LOADED_&_POOLED" : "🛟 RESCUED (AVOIDED_WASTE)"
                self.attachPaidHandler(to: bannerView, placementKey: key, owner: nil)
                self.preloadedBanners[key] = CachedBanner(
                    banner: bannerView,
                    isReady: true,
                    format: format,
                    loadedAt: Date(),
                    adUnitID: adUnitID,
                    requestedScreen: originScreen,
                    wasRescued: !wasPreload
                )
                self.bannerOrder.removeAll { $0 == key }
                self.bannerOrder.append(key)
                self.adFlowLog(stage, "format=Banner(\(format)) key='\(key)' id='\(adUnitID)' originScreen=\(originScreen) -> savedToPool")
                NotificationCenter.default.post(name: AdManager.rescuedAdDidBecomeAvailableNotification, object: nil)
            }
        }
    }
    
    func bannerView(_ bannerView: BannerView, didFailToReceiveAdWithError error: Error) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            guard let key = self.loadingBannerViews.first(where: { $0.value === bannerView })?.key else { return }
            
            self.loadingBannerViews.removeValue(forKey: key)
            let format = self.loadingBannerFormats.removeValue(forKey: key) ?? .adaptive
            let origin = self.loadingBannerOrigins.removeValue(forKey: key)
            let pending = self.pendingBannerRequests.removeValue(forKey: key)
            
            self.adFlowLog("❌ LOAD_FAIL", "format=Banner(\(format)) key='\(key)' id='\(origin?.adUnitID ?? "")' origin=\(origin?.screen ?? "?") error='\(error.localizedDescription)'")
            
            if let pending = pending, let owner = pending.owner, Self.isViewControllerActive(owner) {
                pending.onFail()
            }
        }
    }
    
    // MARK: - NativeAdLoaderDelegate
    
    func adLoader(_ adLoader: AdLoader, didReceive nativeAd: NativeAd) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            guard let reqKey = self.nativeAdLoaders.first(where: { $0.value === adLoader })?.key else { return }
            
            self.nativeAdLoaders.removeValue(forKey: reqKey)
            let origin = self.loadingNativeOrigins.removeValue(forKey: reqKey)
            let pending = self.pendingNativeRequests.removeValue(forKey: reqKey)
            let poolKey = pending?.placementIdKey ?? origin?.placementIdKey ?? reqKey
            
            if PremiumManager.shared.isPremium {
                self.adFlowLog("🗑️ WASTED_CLEARED", "format=Native key='\(poolKey)' reason=becamePremiumDuringLoad")
                return
            }
            
            let adUnitID = origin?.adUnitID ?? ""
            let originScreen = pending?.screenName ?? origin?.screen ?? "Preload"
            
            if let pending = pending, let owner = pending.owner, Self.isViewControllerActive(owner) {
                let liveScreen = Self.screenName(from: owner)
                nativeAd.rootViewController = owner
                self.attachPaidHandler(to: nativeAd, placementKey: poolKey, owner: owner)
                self.adFlowLog("✅ LOADED_&_DELIVERED", "format=Native key='\(poolKey)' req='\(reqKey)' id='\(adUnitID)' -> liveScreen=\(liveScreen)")
                pending.onReceive(nativeAd)
            } else {
                // Zero-Waste Rescue: requester dismissed/exited before NativeAd arrived -> save to shared pool!
                let wasPreload = (pending == nil)
                let stage = wasPreload ? "✅ LOADED_&_POOLED" : "🛟 RESCUED (AVOIDED_WASTE)"
                let saveKey = self.preloadedNativeAds[poolKey] == nil ? poolKey : reqKey
                self.attachPaidHandler(to: nativeAd, placementKey: poolKey, owner: nil)
                self.preloadedNativeAds[saveKey] = CachedNative(
                    ad: nativeAd,
                    loadedAt: Date(),
                    adUnitID: adUnitID,
                    requestedScreen: originScreen,
                    wasRescued: !wasPreload
                )
                self.nativeOrder.removeAll { $0 == saveKey }
                self.nativeOrder.append(saveKey)
                self.adFlowLog(stage, "format=Native key='\(saveKey)' id='\(adUnitID)' originScreen=\(originScreen) -> savedToPool")
                NotificationCenter.default.post(name: AdManager.rescuedAdDidBecomeAvailableNotification, object: nil)
            }
        }
    }
    
    func adLoader(_ adLoader: AdLoader, didFailToReceiveAdWithError error: Error) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            guard let reqKey = self.nativeAdLoaders.first(where: { $0.value === adLoader })?.key else { return }
            
            self.nativeAdLoaders.removeValue(forKey: reqKey)
            let origin = self.loadingNativeOrigins.removeValue(forKey: reqKey)
            let pending = self.pendingNativeRequests.removeValue(forKey: reqKey)
            
            self.adFlowLog("❌ LOAD_FAIL", "format=Native key='\(reqKey)' id='\(origin?.adUnitID ?? "")' origin=\(origin?.screen ?? "?") error='\(error.localizedDescription)'")
            
            if let pending = pending, let owner = pending.owner, Self.isViewControllerActive(owner) {
                pending.onFail()
            }
        }
    }
    
    // MARK: - FullScreenContentDelegate
    
    func adDidDismissFullScreenContent(_ ad: FullScreenPresentingAd) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.isPresentingFullScreenAd = false
            self.lastFullScreenAdShownAt = Date()
            
            if ad is RewardedAd {
                let earned = self.didEarnCurrentReward
                let onEarned = self.activeRewardedOnEarned
                let onClosed = self.activeRewardedOnClosedWithoutReward
                let info = self.lastPresentedRewarded
                self.didEarnCurrentReward = false
                self.activeRewardedOnEarned = nil
                self.activeRewardedOnClosedWithoutReward = nil
                self.lastPresentedRewarded = nil
                
                self.adFlowLog(earned ? "🏁 DISMISSED_REWARDED" : "💸 DISMISSED_NO_REWARD", "format=Rewarded key='\(info?.placementKey ?? "?")' shownOn=\(info?.screen ?? "?") earned=\(earned)")
                if earned {
                    onEarned?()
                } else {
                    onClosed?()
                }
                return
            }
            
            let info = self.lastPresentedInterstitial
            self.lastPresentedInterstitial = nil
            self.adFlowLog("🏁 DISMISSED", "format=Interstitial key='\(info?.placementKey ?? "?")' shownOn=\(info?.screen ?? "?")")
            
            let callback = self.onInterstitialDismissed
            self.onInterstitialDismissed = nil
            callback?()
        }
    }
    
    func ad(_ ad: FullScreenPresentingAd, didFailToPresentFullScreenContentWithError error: Error) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.isPresentingFullScreenAd = false
            
            if ad is RewardedAd {
                let onClosed = self.activeRewardedOnClosedWithoutReward
                let info = self.lastPresentedRewarded
                self.didEarnCurrentReward = false
                self.activeRewardedOnEarned = nil
                self.activeRewardedOnClosedWithoutReward = nil
                self.lastPresentedRewarded = nil
                self.adFlowLog("💥 SHOW_FAIL", "format=Rewarded key='\(info?.placementKey ?? "?")' screen=\(info?.screen ?? "?") error='\(error.localizedDescription)'")
                onClosed?()
                return
            }
            
            let info = self.lastPresentedInterstitial
            self.lastPresentedInterstitial = nil
            self.adFlowLog("💥 SHOW_FAIL", "format=Interstitial key='\(info?.placementKey ?? "?")' screen=\(info?.screen ?? "?") error='\(error.localizedDescription)'")
            let callback = self.onInterstitialDismissed
            self.onInterstitialDismissed = nil
            callback?()
        }
    }
}
