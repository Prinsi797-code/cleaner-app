//
//  RewardedAdManager.swift
//  Cleanify
//

import UIKit
import FirebaseRemoteConfig
import GoogleMobileAds

class RewardedAdManager: NSObject {
    static let shared = RewardedAdManager()
    
    override private init() {
        super.init()
    }
    
    private func getRewardAdUnitID() -> String? {
        let rc = RemoteConfig.remoteConfig()
        let adUnitID = (rc.configValue(forKey: "sub_reward_id").stringValue ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard AdManager.isValidAdUnitID(adUnitID) else {
            return nil
        }
        return adUnitID
    }
    
    func isFeatureToggleEnabled(_ toggleKey: String) -> Bool {
        if PremiumManager.shared.isPremium || !GoogleMobileAdsConsentManager.shared.canRequestAds { return false }
        let isEnabled = RemoteConfig.remoteConfig().configValue(forKey: toggleKey).boolValue
        return isEnabled && getRewardAdUnitID() != nil
    }
    
    func preloadRewardedAd(originScreen: String = "Preload") {
        AdManager.shared.preloadRewardedAd(placementIdKey: "sub_reward_id", toggleKey: nil, originScreen: originScreen)
    }
    
    func isAdRequired(key: String = "reward") -> Bool {
        if PremiumManager.shared.isPremium || !GoogleMobileAdsConsentManager.shared.canRequestAds { return false }
        return getRewardAdUnitID() != nil
    }
    
    func canShowAd() -> Bool {
        if !isAdRequired() { return true }
        return AdManager.shared.hasAnyReadyRewardedAd
    }
    
    func loadAdOnDemand(completion: @escaping (Bool) -> Void) {
        if !isAdRequired() {
            completion(true)
            return
        }
        if AdManager.shared.hasAnyReadyRewardedAd {
            completion(true)
            return
        }
        var didComplete = false
        var loadObs: NSObjectProtocol?
        var failObs: NSObjectProtocol?
        
        let cleanup = {
            if let obs = loadObs { NotificationCenter.default.removeObserver(obs) }
            if let obs = failObs { NotificationCenter.default.removeObserver(obs) }
            loadObs = nil
            failObs = nil
        }
        
        loadObs = NotificationCenter.default.addObserver(forName: AdManager.rewardedAdDidLoadNotification, object: nil, queue: .main) { _ in
            guard !didComplete else { return }
            didComplete = true
            cleanup()
            completion(true)
        }
        failObs = NotificationCenter.default.addObserver(forName: AdManager.rewardedAdDidFailNotification, object: nil, queue: .main) { _ in
            guard !didComplete else { return }
            didComplete = true
            cleanup()
            completion(false)
        }
        
        preloadRewardedAd(originScreen: "OnDemand")
    }
    
    func showRewardedAd(from vc: UIViewController, rewardType: String = "compress_or_clean", completion: @escaping (Bool) -> Void) {
        if !isAdRequired() {
            completion(true)
            return
        }
        
        AdManager.shared.showRewardedIfAvailable(
            placementIdKey: "sub_reward_id",
            toggleKey: nil,
            from: vc,
            action: rewardType,
            onReward: {
                AnalyticsManager.shared.logRewardedAdCompleted(rewardType: rewardType)
                completion(true)
            },
            onUnavailableOrClosedWithoutReward: {
                completion(false)
            }
        )
    }
    
    /// Presents pooled rewarded ad immediately, or loads on demand with cancelable spinner (rescuing loaded ads if cancelled!).
    func presentWithLoadingIfNeeded(from vc: UIViewController, rewardType: String, completion: @escaping (Bool) -> Void) {
        if PremiumManager.shared.isPremium || !isAdRequired() {
            completion(true)
            return
        }
        
        var didCancel = false
        var loadingAlert: UIAlertController?
        
        AdManager.shared.loadAndShowRewardedAd(
            placementIdKey: "sub_reward_id",
            toggleKey: nil,
            from: vc,
            action: rewardType,
            shouldPresent: { [weak vc] in
                guard !didCancel, let vc = vc else { return false }
                return AdManager.isViewControllerActive(vc)
            },
            onNeedWait: { [weak vc] in
                guard let vc = vc else { return }
                let alert = UIAlertController(title: L("common.loading_ad"), message: nil, preferredStyle: .alert)
                let spinnerVC = UIViewController()
                spinnerVC.preferredContentSize = CGSize(width: 240, height: 70)
                let indicator = UIActivityIndicatorView(style: .large)
                indicator.translatesAutoresizingMaskIntoConstraints = false
                indicator.startAnimating()
                spinnerVC.view.addSubview(indicator)
                NSLayoutConstraint.activate([
                    indicator.centerXAnchor.constraint(equalTo: spinnerVC.view.centerXAnchor),
                    indicator.centerYAnchor.constraint(equalTo: spinnerVC.view.centerYAnchor)
                ])
                alert.setValue(spinnerVC, forKey: "contentViewController")
                alert.addAction(UIAlertAction(title: L("common.cancel"), style: .cancel, handler: { _ in
                    didCancel = true
                }))
                loadingAlert = alert
                vc.present(alert, animated: true)
            },
            onReadyToDismissPrompt: { readyToShow in
                if let alert = loadingAlert {
                    loadingAlert = nil
                    alert.dismiss(animated: true) {
                        readyToShow()
                    }
                } else {
                    readyToShow()
                }
            },
            onLoadFailed: {
                if let alert = loadingAlert {
                    loadingAlert = nil
                    alert.dismiss(animated: true) {
                        completion(false)
                    }
                } else {
                    completion(false)
                }
            },
            onReward: {
                AnalyticsManager.shared.logRewardedAdCompleted(rewardType: rewardType)
                completion(true)
            },
            onClosedWithoutReward: {
                completion(false)
            }
        )
    }
}
