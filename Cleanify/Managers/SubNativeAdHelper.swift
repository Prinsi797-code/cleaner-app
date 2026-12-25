//
//  SubNativeAdHelper.swift
//  Cleanify
//
//  Zero-Waste Shared Native Ad loader & renderer powered by AdManager's pool & rescue.
//

import UIKit
import FirebaseRemoteConfig
import GoogleMobileAds

class SubNativeAdHelper: NSObject, NativeAdDelegate {
    
    weak var containerView: UIView?
    weak var viewController: UIViewController?
    weak var heightConstraint: NSLayoutConstraint?
    
    let toggleKey: String
    let placementIdKey: String
    let fallbackPlacementIdKeys: [String]
    let analyticsPlacement: String
    let defaultCardHeight: CGFloat
    let compactMode: Bool
    let useBannerView: Bool
    let requestKey: String?
    
    private(set) var nativeAd: NativeAd?
    private var isLoading = false
    private var isCollapsed = false
    private var hasRecordedImpression = false
    
    var onAdLoaded: ((NativeAd) -> Void)?
    var onAdFailed: (() -> Void)?
    
    init(
        containerView: UIView,
        viewController: UIViewController,
        heightConstraint: NSLayoutConstraint? = nil,
        toggleKey: String = "sub_native_show",
        placementIdKey: String = "sub_native_id",
        fallbackPlacementIdKeys: [String]? = nil,
        analyticsPlacement: String = "sub_native",
        requestKey: String? = nil,
        defaultCardHeight: CGFloat = 180,
        compactMode: Bool = false,
        useBannerView: Bool = false
    ) {
        self.containerView = containerView
        self.viewController = viewController
        self.heightConstraint = heightConstraint
        self.toggleKey = toggleKey
        self.placementIdKey = placementIdKey
        self.fallbackPlacementIdKeys = fallbackPlacementIdKeys
            ?? ["sub_native_id", "main_preload_native_id"].filter { $0 != placementIdKey }
        self.analyticsPlacement = analyticsPlacement
        self.requestKey = requestKey
        self.defaultCardHeight = defaultCardHeight
        self.compactMode = compactMode
        self.useBannerView = useBannerView
        super.init()
    }
    
    deinit {
        if let ad = nativeAd, !hasRecordedImpression, !PremiumManager.shared.isPremium {
            let pKey = placementIdKey
            let origin = analyticsPlacement
            DispatchQueue.main.async {
                AdManager.shared.rescueNativeAd(ad, placementIdKey: pKey, originScreen: origin)
            }
        }
    }
    
    func displayCachedAd(_ nativeAd: NativeAd) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self, let container = self.containerView else { return }
            self.isCollapsed = false
            self.render(nativeAd: nativeAd, in: container)
        }
    }
    
    func loadUsingCachedRemoteConfig(allowPreloaded: Bool = true) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.isCollapsed = false
            if PremiumManager.shared.isPremium || !GoogleMobileAdsConsentManager.shared.canRequestAds {
                self.collapse()
                return
            }
            self.requestFromPool()
        }
    }
    
    func fetchRemoteConfigAndLoadNativeAd(allowPreloaded: Bool = true) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.isCollapsed = false
            if PremiumManager.shared.isPremium || !GoogleMobileAdsConsentManager.shared.canRequestAds {
                self.collapse()
                return
            }
            
            let rc = RemoteConfig.remoteConfig()
            let cachedShow = rc.configValue(forKey: self.toggleKey).boolValue
            let cachedID = AdManager.shared.resolveAdUnitID(
                primaryKey: self.placementIdKey,
                fallbackKeys: self.fallbackPlacementIdKeys
            )
            
            if cachedShow && AdManager.isValidAdUnitID(cachedID) {
                self.requestFromPool()
                return
            }
            if AdManager.shared.hasFetchedRemoteConfig {
                AdManager.shared.adFlowLog("⏭️ SKIP_REQUEST", "format=Native key='\(self.placementIdKey)' reason=\(cachedShow ? "emptyID" : "toggle(\(self.toggleKey))=false")")
                self.collapse()
                self.onAdFailed?()
                return
            }
            
            AdManager.shared.fetchRemoteConfig { [weak self] in
                DispatchQueue.main.async {
                    guard let self = self, !self.isCollapsed else { return }
                    let isEnabled = rc.configValue(forKey: self.toggleKey).boolValue
                    let adUnitID = AdManager.shared.resolveAdUnitID(
                        primaryKey: self.placementIdKey,
                        fallbackKeys: self.fallbackPlacementIdKeys
                    )
                    if isEnabled && AdManager.isValidAdUnitID(adUnitID) {
                        self.requestFromPool()
                    } else {
                        self.collapse()
                        self.onAdFailed?()
                    }
                }
            }
        }
    }
    
    private func requestFromPool() {
        guard let vc = viewController, !isLoading, nativeAd == nil else { return }
        isLoading = true
        
        let pKey = placementIdKey
        let origin = analyticsPlacement
        AdManager.shared.requestOrReuseNativeAd(
            placementIdKey: placementIdKey,
            toggleKey: toggleKey,
            fallbackPlacementIdKeys: fallbackPlacementIdKeys,
            requestKey: requestKey,
            forceFresh: false,
            owner: vc,
            onReceive: { [weak self] receivedAd in
                guard let self = self else {
                    AdManager.shared.rescueNativeAd(receivedAd, placementIdKey: pKey, originScreen: origin)
                    return
                }
                self.isLoading = false
                if self.isCollapsed {
                    // Caller hid/finished slot before ad arrived -> rescue back to pool!
                    AdManager.shared.rescueNativeAd(receivedAd, placementIdKey: self.placementIdKey, originScreen: self.analyticsPlacement)
                    return
                }
                guard let container = self.containerView else {
                    AdManager.shared.rescueNativeAd(receivedAd, placementIdKey: self.placementIdKey, originScreen: self.analyticsPlacement)
                    return
                }
                self.render(nativeAd: receivedAd, in: container)
            },
            onFail: { [weak self] in
                guard let self = self else { return }
                self.isLoading = false
                self.collapse()
                self.onAdFailed?()
            }
        )
    }
    
    func render(nativeAd: NativeAd, in containerView: UIView) {
        self.nativeAd = nativeAd
        self.hasRecordedImpression = false
        self.isLoading = false
        
        let unitID = nativeAd.responseInfo.loadedAdNetworkResponseInfo?.adUnitMapping["adUnit"] as? String
            ?? (RemoteConfig.remoteConfig().configValue(forKey: placementIdKey).stringValue ?? placementIdKey)
        let placementName = analyticsPlacement
        let adSource = nativeAd.responseInfo.loadedAdNetworkResponseInfo?.adSourceName
        let screenName = AdManager.screenName(from: viewController)
        
        nativeAd.delegate = self
        nativeAd.paidEventHandler = { adValue in
            AnalyticsManager.shared.logAdPaidImpression(
                adUnitID: unitID,
                adFormat: "native",
                placement: placementName,
                adSource: adSource,
                screenName: screenName,
                precisionRaw: adValue.precision.rawValue,
                value: adValue.value,
                currencyCode: adValue.currencyCode
            )
            AdManager.shared.adFlowLog("💰 PAID_IMPRESSION", "format=native key='\(placementName)' screen=\(screenName) value=\(adValue.value) \(adValue.currencyCode)")
        }
        
        containerView.subviews.forEach { $0.removeFromSuperview() }
        
        if useBannerView {
            let bannerView = CompactNativeAdBannerView()
            bannerView.backgroundColor = .secondarySystemGroupedBackground
            bannerView.translatesAutoresizingMaskIntoConstraints = false
            containerView.addSubview(bannerView)
            
            NSLayoutConstraint.activate([
                bannerView.topAnchor.constraint(equalTo: containerView.topAnchor),
                bannerView.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
                bannerView.trailingAnchor.constraint(equalTo: containerView.trailingAnchor),
                bannerView.bottomAnchor.constraint(equalTo: containerView.bottomAnchor)
            ])
            
            bannerView.populate(with: nativeAd)
        } else {
            let cardView = NativeAdCardView()
            cardView.translatesAutoresizingMaskIntoConstraints = false
            containerView.addSubview(cardView)
            
            NSLayoutConstraint.activate([
                cardView.topAnchor.constraint(equalTo: containerView.topAnchor),
                cardView.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
                cardView.trailingAnchor.constraint(equalTo: containerView.trailingAnchor),
                cardView.bottomAnchor.constraint(equalTo: containerView.bottomAnchor)
            ])
            
            cardView.populate(with: nativeAd, compactMode: compactMode)
        }
        heightConstraint?.constant = defaultCardHeight
        containerView.isHidden = false
        containerView.layoutIfNeeded()
        
        if AdManager.shared.markNativeDisplayIfFirstTime(nativeAd, on: viewController) {
            AdManager.shared.logScreenDisplay(format: "Native", key: analyticsPlacement, on: viewController)
        }
        onAdLoaded?(nativeAd)
    }
    
    func collapse() {
        isCollapsed = true
        isLoading = false
        if let ad = nativeAd, !hasRecordedImpression, !PremiumManager.shared.isPremium {
            nativeAd = nil
            AdManager.shared.rescueNativeAd(ad, placementIdKey: placementIdKey, originScreen: analyticsPlacement)
        }
        heightConstraint?.constant = 0
        containerView?.isHidden = true
    }
    
    // MARK: - NativeAdDelegate
    func nativeAdDidRecordImpression(_ nativeAd: NativeAd) {
        hasRecordedImpression = true
        print("👁️ [\(type(of: self))] Native Ad IMPRESSION recorded for \(analyticsPlacement)!")
        AnalyticsManager.shared.logNativeAdImpression(placement: analyticsPlacement)
    }
}
