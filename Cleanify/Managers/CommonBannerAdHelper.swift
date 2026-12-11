//
//  CommonBannerAdHelper.swift
//  Cleanify
//
//  Created by Aniket Dhandhukiya on 20/11/26.
//

import UIKit
import FirebaseRemoteConfig
import GoogleMobileAds

class CommonBannerAdHelper: NSObject, BannerViewDelegate {
    
    private weak var containerView: UIView?
    private weak var viewController: UIViewController?
    private weak var heightConstraint: NSLayoutConstraint?
    
    private var bannerView: BannerView?
    private var isAdLoading = false
    var onAdLoaded: (() -> Void)?
    
    init(containerView: UIView, viewController: UIViewController, heightConstraint: NSLayoutConstraint? = nil) {
        self.containerView = containerView
        self.viewController = viewController
        self.heightConstraint = heightConstraint
        super.init()
        
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handlePremiumStatusChange),
            name: .premiumStatusChanged,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleConsentStatusChange),
            name: .consentStatusChanged,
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
    
    @objc private func handleConsentStatusChange() {
        if !GoogleMobileAdsConsentManager.shared.canRequestAds {
            hideBanner()
        }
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
        if PremiumManager.shared.isPremium || !GoogleMobileAdsConsentManager.shared.canRequestAds {
            hideBanner()
            return
        }
        
        guard let vc = viewController else { return }
        
        let remoteConfig = RemoteConfig.remoteConfig()
        
        // 1. Check cached Remote Config value immediately to start loading without network delay
        let cachedShow = remoteConfig.configValue(forKey: "common_banner_show").boolValue
        let cachedID = (remoteConfig.configValue(forKey: "common_banner_id").stringValue ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        
        print("🔍 [CommonBannerAdHelper] Checking cached Remote Config: show=\(cachedShow), id='\(cachedID)'")
        
        if cachedShow && !cachedID.isEmpty && cachedID != "(empty string)" && (cachedID.contains("ca-app-pub-") || cachedID.contains("/")) {
            print("🚀 [CommonBannerAdHelper] Loading banner immediately from cached config ID: \(cachedID)")
            self.loadBanner(adUnitID: cachedID, in: vc)
        }
        
        // 2. Fetch latest from network with 0 minimumFetchInterval
        let settings = RemoteConfigSettings()
        settings.minimumFetchInterval = 0
        remoteConfig.configSettings = settings
        
        remoteConfig.fetchAndActivate { [weak self] status, error in
            DispatchQueue.main.async {
                guard let self = self, let vc = self.viewController else { return }
                
                let statusStr: String
                switch status {
                case .successFetchedFromRemote: statusStr = "successFetchedFromRemote (Fresh from Server)"
                case .successUsingPreFetchedData: statusStr = "successUsingPreFetchedData (Cached Data Used)"
                case .error: statusStr = "error"
                @unknown default: statusStr = "unknown (\(status.rawValue))"
                }
                
                print("ℹ️ [CommonBannerAdHelper] Fetch status: \(statusStr)")
                if let error = error {
                    print("⚠️ [CommonBannerAdHelper] RemoteConfig fetch error: \(error.localizedDescription)")
                }
                
                let showVal = remoteConfig.configValue(forKey: "common_banner_show")
                let idVal = remoteConfig.configValue(forKey: "common_banner_id")
                
                let isEnabled = showVal.boolValue
                let adUnitID = (idVal.stringValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                
                let remoteKeys = remoteConfig.allKeys(from: .remote)
                print("ℹ️ [CommonBannerAdHelper] Remote keys count: \(remoteKeys.count), contains common_banner_show: \(remoteKeys.contains("common_banner_show"))")
                print("ℹ️ [CommonBannerAdHelper] RemoteConfig fetched -> common_banner_show=\(isEnabled) (source: \(showVal.source.rawValue)), common_banner_id='\(adUnitID)' (source: \(idVal.source.rawValue))")
                
                if PremiumManager.shared.isPremium {
                    self.hideBanner()
                    return
                }
                
                if isEnabled && !adUnitID.isEmpty && adUnitID != "(empty string)" && (adUnitID.contains("ca-app-pub-") || adUnitID.contains("/")) {
                    if self.bannerView == nil && !self.isAdLoading {
                        print("🚀 [CommonBannerAdHelper] Loading banner from fetched RemoteConfig: \(adUnitID)")
                        self.loadBanner(adUnitID: adUnitID, in: vc)
                    }
                } else {
                    print("ℹ️ [CommonBannerAdHelper] Banner is disabled or ID empty in RemoteConfig.")
                    self.hideBanner()
                    
                    // If we got pre-fetched cached data on initial app boot, retry once after 2 seconds to get fresh remote values
                    if status == .successUsingPreFetchedData && !remoteKeys.contains("common_banner_show") {
                        print("⏳ [CommonBannerAdHelper] Key not found in local cache. Scheduling background retry in 2 seconds...")
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
                            self?.retryFetch()
                        }
                    }
                }
            }
        }
    }
    
    private func retryFetch() {
        guard let vc = viewController, !PremiumManager.shared.isPremium, bannerView == nil, !isAdLoading else { return }
        let remoteConfig = RemoteConfig.remoteConfig()
        let settings = RemoteConfigSettings()
        settings.minimumFetchInterval = 0
        remoteConfig.configSettings = settings
        
        remoteConfig.fetchAndActivate { [weak self] status, error in
            DispatchQueue.main.async {
                guard let self = self, let vc = self.viewController else { return }
                let isEnabled = remoteConfig.configValue(forKey: "common_banner_show").boolValue
                let adUnitID = (remoteConfig.configValue(forKey: "common_banner_id").stringValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                print("🔄 [CommonBannerAdHelper] Retry result: show=\(isEnabled), id='\(adUnitID)'")
                if isEnabled && !adUnitID.isEmpty && (adUnitID.contains("ca-app-pub-") || adUnitID.contains("/")) {
                    self.loadBanner(adUnitID: adUnitID, in: vc)
                }
            }
        }
    }
    
    private func loadBanner(adUnitID: String, in vc: UIViewController) {
        guard GoogleMobileAdsConsentManager.shared.canRequestAds else {
            hideBanner()
            return
        }
        guard !isAdLoading else { return }
        isAdLoading = true
        
        bannerView?.removeFromSuperview()
        
        let screenWidth = vc.view.frame.size.width > 0 ? vc.view.frame.size.width : UIScreen.main.bounds.width
        let adSize = currentOrientationAnchoredAdaptiveBanner(width: screenWidth)
        let adView = BannerView(adSize: adSize)
        adView.adUnitID = adUnitID
        adView.rootViewController = vc
        adView.delegate = self
        adView.translatesAutoresizingMaskIntoConstraints = false
        self.bannerView = adView
        
        setupBannerView(adView)
        adView.load(Request())
        print("⏳ [CommonBannerAdHelper] Banner request sent for ID: \(adUnitID)")
    }
    
    private func setupBannerView(_ adView: BannerView) {
        guard let containerView = containerView else { return }
        containerView.subviews.forEach { $0.removeFromSuperview() }
        adView.translatesAutoresizingMaskIntoConstraints = false
        containerView.addSubview(adView)
        
        NSLayoutConstraint.activate([
            adView.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
            adView.trailingAnchor.constraint(equalTo: containerView.trailingAnchor),
            adView.topAnchor.constraint(equalTo: containerView.topAnchor),
            adView.heightAnchor.constraint(equalToConstant: adView.adSize.size.height)
        ])
    }
    
    private func showBanner() {
        guard let containerView = containerView, let bannerView = bannerView else { return }
        let adHeight = bannerView.adSize.size.height
        let finalHeight = adHeight > 0 ? adHeight : 50
        heightConstraint?.constant = finalHeight
        containerView.isHidden = false
        isAdLoading = false
        UIView.animate(withDuration: 0.25) {
            containerView.superview?.layoutIfNeeded()
        }
        onAdLoaded?()
    }
    
    // MARK: - BannerViewDelegate
    func bannerViewDidReceiveAd(_ bannerView: BannerView) {
        print("✅ [CommonBannerAdHelper] Banner ad received successfully! Height: \(bannerView.adSize.size.height)")
        showBanner()
    }
    
    func bannerView(_ bannerView: BannerView, didFailToReceiveAdWithError error: Error) {
        print("❌ [CommonBannerAdHelper] Banner ad failed to load: \(error.localizedDescription)")
        hideBanner()
    }
}
