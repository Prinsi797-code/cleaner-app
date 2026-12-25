import UIKit
import FirebaseRemoteConfig
import GoogleMobileAds

class AppOpenAdManager: NSObject, FullScreenContentDelegate {
    static let shared = AppOpenAdManager()
    
    private enum LoadOrigin: String {
        case coldStart = "ColdStart"
        case background = "Background"
    }
    
    private var appOpenAd: AppOpenAd?
    private var isLoadingAd = false
    private var isShowingAd = false
    private var loadTime: Date?
    private var lastAdShowTime: Date?
    private var currentLoadOrigin: LoadOrigin = .coldStart
    private var backgroundTaskID: UIBackgroundTaskIdentifier = .invalid
    
    // Cold-start wait support
    private var coldStartWaitTimer: DispatchWorkItem?
    private var coldStartPresentBlock: (() -> Void)?
    
    // Resume wait support (if user returns from background while background request is still in-flight)
    private var resumePresentDeadline: Date?
    private var resumeWaitTimer: DispatchWorkItem?
    
    private var pendingColdStartCompletion: (() -> Void)?
    
    private override init() {
        super.init()
    }
    
    deinit {
        endBackgroundLoadTask()
    }
    
    // MARK: - Remote Config Helpers
    private func isAppOpenAdEnabled(remoteConfig: RemoteConfig) -> Bool {
        if PremiumManager.shared.isPremium { return false }
        return remoteConfig.configValue(forKey: "main_app_open_show").boolValue
    }
    
    private func isColdStartAppOpenEnabled(remoteConfig: RemoteConfig) -> Bool {
        guard isAppOpenAdEnabled(remoteConfig: remoteConfig) else { return false }
        let coldVal = remoteConfig.configValue(forKey: "main_cold_open_show")
        // Enable cold start by default whenever main_app_open_show is true,
        // unless Remote Config explicitly sets main_cold_open_show = false.
        if coldVal.source == .remote && !coldVal.boolValue {
            return false
        }
        return true
    }
    
    private func getAppOpenAdUnitID(remoteConfig: RemoteConfig) -> String? {
        let mainID = (remoteConfig.configValue(forKey: "main_app_open_id").stringValue ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if AdManager.isValidAdUnitID(mainID) {
            return mainID
        }
        let fallbackID = (remoteConfig.configValue(forKey: "app_open_id").stringValue ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if AdManager.isValidAdUnitID(fallbackID) {
            return fallbackID
        }
        return nil
    }
    
    private func isAdValidAndFresh() -> Bool {
        guard appOpenAd != nil, let loadTime = loadTime else { return false }
        return Date().timeIntervalSince(loadTime) < 4 * 3600
    }
    
    // MARK: - Fetch and Load Ad
    private func beginBackgroundLoadTask() {
        guard backgroundTaskID == .invalid else { return }
        backgroundTaskID = UIApplication.shared.beginBackgroundTask(withName: "AppOpenPreload") { [weak self] in
            self?.endBackgroundLoadTask()
        }
    }
    
    private func endBackgroundLoadTask() {
        guard backgroundTaskID != .invalid else { return }
        let id = backgroundTaskID
        backgroundTaskID = .invalid
        UIApplication.shared.endBackgroundTask(id)
    }
    
    func preloadOnEnterBackground() {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            if PremiumManager.shared.isPremium ||
               !GoogleMobileAdsConsentManager.shared.canRequestAds ||
               !UserDefaults.standard.bool(forKey: "onboarding_completed") ||
               self.isShowingAd {
                return
            }
            let rc = RemoteConfig.remoteConfig()
            guard self.isAppOpenAdEnabled(remoteConfig: rc) else { return }
            if self.isAdValidAndFresh() || self.isLoadingAd { return }
            
            self.beginBackgroundLoadTask()
            self.startLoad(origin: .background)
        }
    }
    
    func preloadForColdStart() {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            if PremiumManager.shared.isPremium ||
               !GoogleMobileAdsConsentManager.shared.canRequestAds ||
               !UserDefaults.standard.bool(forKey: "onboarding_completed") {
                return
            }
            if self.isAdValidAndFresh() || self.isLoadingAd { return }
            self.startLoad(origin: .coldStart)
        }
    }
    
    func fetchAndLoadAd() {
        preloadForColdStart()
    }
    
    private func startLoad(origin: LoadOrigin) {
        if self.isAdValidAndFresh() || self.isLoadingAd {
            self.endBackgroundLoadTask()
            return
        }
        self.appOpenAd = nil
        self.isLoadingAd = true
        self.currentLoadOrigin = origin
        
        let remoteConfig = RemoteConfig.remoteConfig()
        let isAllowed = (origin == .coldStart)
            ? self.isColdStartAppOpenEnabled(remoteConfig: remoteConfig)
            : self.isAppOpenAdEnabled(remoteConfig: remoteConfig)
        if let cachedID = self.getAppOpenAdUnitID(remoteConfig: remoteConfig), isAllowed {
            self.loadAppOpenAd(adUnitID: cachedID, origin: origin)
            return
        }
        if AdManager.shared.hasFetchedRemoteConfig {
            self.isLoadingAd = false
            self.endBackgroundLoadTask()
            self.resolvePendingColdStart()
            AdManager.shared.adFlowLog("⏭️ SKIP_REQUEST", "format=AppOpen key='main_app_open_id' origin=\(origin.rawValue) reason=disabledOrEmpty")
            return
        }
        
        AdManager.shared.fetchRemoteConfig { [weak self] in
            DispatchQueue.main.async {
                guard let self = self else { return }
                let stillAllowed = (origin == .coldStart)
                    ? self.isColdStartAppOpenEnabled(remoteConfig: remoteConfig)
                    : self.isAppOpenAdEnabled(remoteConfig: remoteConfig)
                guard stillAllowed, let adUnitID = self.getAppOpenAdUnitID(remoteConfig: remoteConfig) else {
                    self.isLoadingAd = false
                    self.endBackgroundLoadTask()
                    self.resolvePendingColdStart()
                    AdManager.shared.adFlowLog("⏭️ SKIP_REQUEST", "format=AppOpen key='main_app_open_id' origin=\(origin.rawValue) reason=disabledOrEmpty")
                    return
                }
                self.loadAppOpenAd(adUnitID: adUnitID, origin: origin)
            }
        }
    }
    
    private func loadAppOpenAd(adUnitID: String, origin: LoadOrigin) {
        AdManager.shared.adFlowLog("📡 REQUEST", "format=AppOpen key='main_app_open_id' id='\(adUnitID)' origin=\(origin.rawValue)")
        AppOpenAd.load(with: adUnitID, request: AdManager.shared.makeAdRequest()) { [weak self] ad, error in
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.isLoadingAd = false
                self.endBackgroundLoadTask()
                if let error = error {
                    AdManager.shared.adFlowLog("❌ LOAD_FAIL", "format=AppOpen key='main_app_open_id' origin=\(origin.rawValue) error='\(error.localizedDescription)'")
                    self.clearPendingResumeWait()
                    self.resolvePendingColdStart()
                    return
                }
                guard !PremiumManager.shared.isPremium else {
                    self.clearPendingResumeWait()
                    self.resolvePendingColdStart()
                    return
                }
                ad?.paidEventHandler = { [weak self, weak ad] adValue in
                    guard let self = self else { return }
                    let source = ad?.responseInfo.loadedAdNetworkResponseInfo?.adSourceName
                    let screenName = AdManager.screenName(from: self.getTopMostViewController())
                    AdManager.shared.trackPaidAdValue(
                        adValue,
                        placementKey: "main_app_open_id",
                        format: "app_open",
                        adSource: source,
                        screenName: screenName
                    )
                }
                self.appOpenAd = ad
                self.appOpenAd?.fullScreenContentDelegate = self
                self.loadTime = Date()
                AdManager.shared.adFlowLog("✅ LOADED_&_POOLED", "format=AppOpen key='main_app_open_id' id='\(adUnitID)' origin=\(origin.rawValue)")
                self.resolvePendingColdStart()
                self.tryDeliverToPendingResume()
            }
        }
    }
    
    /// Used on SplashScreen for returning users (`onboarding_completed == true`).
    func showColdStartAdIfAvailable(from viewController: UIViewController, maxWaitSeconds: TimeInterval = 3.5, completion: @escaping () -> Void) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else {
                completion()
                return
            }
            if PremiumManager.shared.isPremium ||
               !GoogleMobileAdsConsentManager.shared.canRequestAds ||
               GoogleMobileAdsConsentManager.shared.isConsentFormPresented ||
               self.isShowingAd ||
               AdManager.shared.isPresentingFullScreenAd {
                completion()
                return
            }
            
            let rc = RemoteConfig.remoteConfig()
            if AdManager.shared.hasFetchedRemoteConfig && !self.isColdStartAppOpenEnabled(remoteConfig: rc) {
                completion()
                return
            }
            
            if self.isAdValidAndFresh(),
               let ad = self.appOpenAd,
               UIApplication.shared.applicationState == .active,
               viewController.presentedViewController == nil {
                self.presentAd(ad, from: viewController, origin: .coldStart, completion: completion)
                return
            }
            
            if !self.isLoadingAd {
                self.preloadForColdStart()
            }
            
            guard self.isLoadingAd else {
                completion()
                return
            }
            
            var didResolve = false
            self.coldStartPresentBlock = { [weak self, weak viewController] in
                guard !didResolve else { return }
                didResolve = true
                self?.coldStartWaitTimer?.cancel()
                self?.coldStartWaitTimer = nil
                self?.coldStartPresentBlock = nil
                
                if let self = self,
                   let vc = viewController,
                   UIApplication.shared.applicationState == .active,
                   vc.view.window != nil,
                   vc.presentedViewController == nil,
                   self.isAdValidAndFresh(),
                   let ad = self.appOpenAd {
                    self.presentAd(ad, from: vc, origin: .coldStart, completion: completion)
                } else {
                    completion()
                }
            }
            
            let timeoutWork = DispatchWorkItem { [weak self] in
                guard !didResolve else { return }
                didResolve = true
                self?.coldStartWaitTimer = nil
                self?.coldStartPresentBlock = nil
                completion()
            }
            self.coldStartWaitTimer = timeoutWork
            DispatchQueue.main.asyncAfter(deadline: .now() + maxWaitSeconds, execute: timeoutWork)
        }
    }
    
    private func resolvePendingColdStart() {
        coldStartPresentBlock?()
    }
    
    private func presentAd(_ ad: AppOpenAd, from viewController: UIViewController, origin: LoadOrigin, completion: (() -> Void)? = nil) {
        isShowingAd = true
        AdManager.shared.setFullScreenAdPresenting(true)
        lastAdShowTime = Date()
        pendingColdStartCompletion = completion
        clearPendingResumeWait()
        appOpenAd = nil
        let screenName = AdManager.screenName(from: viewController)
        AdManager.shared.adFlowLog("👀 SHOW_FULLSCREEN", "format=AppOpen key='main_app_open_id' origin=\(origin.rawValue) -> SHOWN_ON=\(screenName)")
        ad.present(from: viewController)
    }
    
    private func clearPendingResumeWait() {
        resumePresentDeadline = nil
        resumeWaitTimer?.cancel()
        resumeWaitTimer = nil
    }
    
    private func tryDeliverToPendingResume() {
        guard let deadline = resumePresentDeadline else { return }
        clearPendingResumeWait()
        guard Date() <= deadline else { return }
        presentPooledAdOnForeground()
    }
    
    private func presentPooledAdOnForeground() {
        guard !PremiumManager.shared.isPremium,
              GoogleMobileAdsConsentManager.shared.canRequestAds,
              !GoogleMobileAdsConsentManager.shared.isConsentFormPresented,
              !isShowingAd,
              !AdManager.shared.isPresentingFullScreenAd,
              UserDefaults.standard.bool(forKey: "onboarding_completed"),
              isAppOpenAdEnabled(remoteConfig: RemoteConfig.remoteConfig()),
              isAdValidAndFresh(),
              let ad = appOpenAd else {
            return
        }
        
        let now = Date()
        if let lastShow = lastAdShowTime, now.timeIntervalSince(lastShow) < 5.0 {
            AdManager.shared.adFlowLog("⏱️ COOLDOWN_SKIP", "format=AppOpen key='main_app_open_id'")
            return
        }
        
        if let rootVC = getTopMostViewController(),
           !(rootVC is SplashViewController),
           rootVC.presentedViewController == nil,
           !AdManager.isOnboardingOrPaywall(rootVC) {
            presentAd(ad, from: rootVC, origin: .background)
        }
    }
    
    func showAdIfAvailable() {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.endBackgroundLoadTask()
            if PremiumManager.shared.isPremium ||
               !GoogleMobileAdsConsentManager.shared.canRequestAds ||
               GoogleMobileAdsConsentManager.shared.isConsentFormPresented {
                self.appOpenAd = nil
                self.clearPendingResumeWait()
                return
            }
            guard !self.isShowingAd, !AdManager.shared.isPresentingFullScreenAd else { return }
            guard UserDefaults.standard.bool(forKey: "onboarding_completed") else { return }
            
            let remoteConfig = RemoteConfig.remoteConfig()
            guard self.isAppOpenAdEnabled(remoteConfig: remoteConfig) else { return }
            
            if self.isAdValidAndFresh(), self.appOpenAd != nil {
                self.presentPooledAdOnForeground()
                return
            }
            
            // If a background-initiated request is still in-flight, catch it if it finishes within 1.5s
            if self.isLoadingAd {
                self.clearPendingResumeWait()
                self.resumePresentDeadline = Date().addingTimeInterval(1.5)
                let timer = DispatchWorkItem { [weak self] in
                    self?.clearPendingResumeWait()
                }
                self.resumeWaitTimer = timer
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: timer)
            }
        }
    }
    
    // MARK: - FullScreenContentDelegate
    func adDidDismissFullScreenContent(_ ad: FullScreenPresentingAd) {
        AdManager.shared.adFlowLog("🏁 DISMISSED", "format=AppOpen key='main_app_open_id'")
        isShowingAd = false
        AdManager.shared.setFullScreenAdPresenting(false)
        lastAdShowTime = Date()
        appOpenAd = nil
        let coldCompletion = pendingColdStartCompletion
        pendingColdStartCompletion = nil
        // Zero-Waste: do NOT eagerly reload in foreground; next load happens on enterBackground or next cold start.
        coldCompletion?()
    }
    
    func ad(_ ad: FullScreenPresentingAd, didFailToPresentFullScreenContentWithError error: Error) {
        AdManager.shared.adFlowLog("💥 SHOW_FAIL", "format=AppOpen key='main_app_open_id' error='\(error.localizedDescription)'")
        isShowingAd = false
        AdManager.shared.setFullScreenAdPresenting(false)
        appOpenAd = nil
        let coldCompletion = pendingColdStartCompletion
        pendingColdStartCompletion = nil
        coldCompletion?()
    }
    
    // MARK: - Topmost View Controller Helper
    private func getTopMostViewController() -> UIViewController? {
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
              let window = scene.windows.first(where: { $0.isKeyWindow }),
              let rootViewController = window.rootViewController else {
            return nil
        }
        
        var topVC = rootViewController
        while let presented = topVC.presentedViewController, !presented.isBeingDismissed {
            topVC = presented
        }
        return topVC
    }
}
