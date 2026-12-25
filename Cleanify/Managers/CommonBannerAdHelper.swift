//
//  CommonBannerAdHelper.swift
//  Cleanify
//
//  Zero-Waste Banner Helper powered by AdManager's shared pool, rescue & cross-reuse.
//

import UIKit
import FirebaseRemoteConfig
import GoogleMobileAds

class CommonBannerAdHelper: NSObject {
    
    static func preloadNextBanner(from vc: UIViewController) {
        AdManager.shared.preloadBanner(
            placementIdKey: "common_banner_id",
            toggleKey: "common_banner_show",
            format: .adaptive,
            owner: vc
        )
    }
    
    private weak var containerView: UIView?
    private weak var viewController: UIViewController?
    private weak var heightConstraint: NSLayoutConstraint?
    
    private var bannerView: BannerView?
    private var isAdLoading = false
    private let analyticsPlacement: String
    private let preloadNextOnDisplay: Bool
    var onAdLoaded: (() -> Void)?
    
    init(containerView: UIView, viewController: UIViewController, heightConstraint: NSLayoutConstraint? = nil, analyticsPlacement: String = "common_banner", preloadNextOnDisplay: Bool = true) {
        self.containerView = containerView
        self.viewController = viewController
        self.heightConstraint = heightConstraint
        self.analyticsPlacement = analyticsPlacement
        self.preloadNextOnDisplay = preloadNextOnDisplay
        super.init()
        
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handlePremiumStatusChange),
            name: .premiumStatusChanged,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleConsentStatusChanged),
            name: .consentStatusChanged,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleRemoteConfigOrRescueAvailable),
            name: AdManager.remoteConfigDidUpdateNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleRemoteConfigOrRescueAvailable),
            name: AdManager.rescuedAdDidBecomeAvailableNotification,
            object: nil
        )
    }
    
    deinit {
        NotificationCenter.default.removeObserver(self)
    }
    
    @objc private func handlePremiumStatusChange() {
        if PremiumManager.shared.isPremium {
            hideBanner()
        }
    }
    
    @objc private func handleConsentStatusChanged() {
        if !GoogleMobileAdsConsentManager.shared.canRequestAds {
            hideBanner()
        } else if bannerView == nil && !isAdLoading {
            fetchRemoteConfigAndLoadBannerAd()
        }
    }
    
    @objc private func handleRemoteConfigOrRescueAvailable() {
        guard bannerView == nil, !isAdLoading,
              let vc = viewController, AdManager.isViewControllerActive(vc),
              !PremiumManager.shared.isPremium, GoogleMobileAdsConsentManager.shared.canRequestAds else { return }
        fetchRemoteConfigAndLoadBannerAd()
    }
    
    func hideBanner() {
        bannerView?.removeFromSuperview()
        bannerView = nil
        isAdLoading = false
        heightConstraint?.constant = 0
        containerView?.isHidden = true
        containerView?.superview?.layoutIfNeeded()
    }
    
    func fetchRemoteConfigAndLoadBannerAd() {
        guard !PremiumManager.shared.isPremium, GoogleMobileAdsConsentManager.shared.canRequestAds else {
            hideBanner()
            return
        }
        guard let vc = viewController, bannerView == nil, !isAdLoading else { return }
        
        let rc = RemoteConfig.remoteConfig()
        let cachedShow = rc.configValue(forKey: "common_banner_show").boolValue
        let cachedID = (rc.configValue(forKey: "common_banner_id").stringValue ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        
        if cachedShow && AdManager.isValidAdUnitID(cachedID) {
            requestOrReuseFromPool(in: vc)
            return
        }
        if AdManager.shared.hasFetchedRemoteConfig {
            hideBanner()
            return
        }
        
        // Wait for centralized AdManager Remote Config fetch instead of firing duplicate fetchAndActivate
        AdManager.shared.fetchRemoteConfig { [weak self] in
            DispatchQueue.main.async {
                guard let self = self, let vc = self.viewController,
                      self.bannerView == nil, !self.isAdLoading else { return }
                let rc = RemoteConfig.remoteConfig()
                let show = rc.configValue(forKey: "common_banner_show").boolValue
                let adID = (rc.configValue(forKey: "common_banner_id").stringValue ?? "")
                if show && AdManager.isValidAdUnitID(adID) {
                    self.requestOrReuseFromPool(in: vc)
                } else {
                    self.hideBanner()
                }
            }
        }
    }
    
    private func requestOrReuseFromPool(in vc: UIViewController) {
        guard !isAdLoading else { return }
        isAdLoading = true
        
        let width = vc.view.frame.size.width > 0 ? vc.view.frame.size.width : UIScreen.main.bounds.width
        AdManager.shared.requestOrReuseBanner(
            placementIdKey: "common_banner_id",
            toggleKey: "common_banner_show",
            fallbackPlacementIdKeys: ["main_banner_id", "main_preload_banner_id"],
            format: .adaptive,
            width: width,
            owner: vc,
            onReceive: { [weak self] receivedBanner in
                guard let self = self, let owner = self.viewController else { return }
                self.displayBanner(receivedBanner, in: owner)
                // Warm up the next banner in pool only when upcoming screens expect this placement
                if self.preloadNextOnDisplay {
                    Self.preloadNextBanner(from: owner)
                }
            },
            onFail: { [weak self] in
                self?.hideBanner()
            }
        )
    }
    
    private func displayBanner(_ adView: BannerView, in vc: UIViewController) {
        guard let containerView = containerView else {
            isAdLoading = false
            return
        }
        
        bannerView?.removeFromSuperview()
        adView.removeFromSuperview()
        adView.translatesAutoresizingMaskIntoConstraints = false
        containerView.subviews.filter { $0.tag != 9999 }.forEach { $0.removeFromSuperview() }
        containerView.addSubview(adView)
        if let hairline = containerView.subviews.first(where: { $0.tag == 9999 }) {
            containerView.bringSubviewToFront(hairline)
        }
        
        NSLayoutConstraint.activate([
            adView.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
            adView.trailingAnchor.constraint(equalTo: containerView.trailingAnchor),
            adView.topAnchor.constraint(equalTo: containerView.topAnchor),
            adView.heightAnchor.constraint(equalToConstant: adView.adSize.size.height)
        ])
        
        self.bannerView = adView
        self.isAdLoading = false
        let finalHeight = adView.adSize.size.height > 0 ? adView.adSize.size.height : 50
        heightConstraint?.constant = finalHeight
        containerView.isHidden = false
        if containerView.window != nil {
            UIView.animate(withDuration: 0.22, delay: 0, options: [.curveEaseOut, .beginFromCurrentState]) {
                containerView.superview?.layoutIfNeeded()
            }
        } else {
            containerView.superview?.layoutIfNeeded()
        }
        AdManager.shared.logScreenDisplay(format: "Banner", key: "common_banner_id", on: vc)
        onAdLoaded?()
    }
}
