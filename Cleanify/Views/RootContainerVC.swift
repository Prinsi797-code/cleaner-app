//
//  RootContainerVC.swift
//  Cleanify
//

import UIKit
import GoogleMobileAds
import FirebaseRemoteConfig

final class RootContainerVC: UIViewController {

    private let tabController = MainTabBarController()

    // MARK: - Ad Properties
    private let adContainer = UIView()
    private var adHeightConstraint: NSLayoutConstraint!
    private var tabBottomToAdTop: NSLayoutConstraint!
    private var tabBottomToViewBottom: NSLayoutConstraint!
    private var currentAdView: UIView?
    private var isRequestingBottomAd = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground

        embedTabController()
        setupAdContainer()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handlePremiumStatusChanged),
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
        loadBottomAdWaterfall()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if currentAdView == nil && !isRequestingBottomAd && !PremiumManager.shared.isPremium && GoogleMobileAdsConsentManager.shared.canRequestAds {
            loadBottomAdWaterfall()
        }
    }

    private static let tabBarToAdSpacing: CGFloat = 4
    private var isSyncingTabBarSpacing = false

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        
        let currentNav = tabController.selectedViewController as? UINavigationController
        let topVC = currentNav?.topViewController ?? tabController.selectedViewController
        let isChildHidingBar = (topVC?.hidesBottomBarWhenPushed == true) || (currentNav != nil && topVC != currentNav?.viewControllers.first)
        
        if isChildHidingBar && !adContainer.isHidden {
            setAdHidden(true)
        }

        syncTabBarToAdSpacingIfNeeded()
    }

    private func syncTabBarToAdSpacingIfNeeded() {
        guard !isSyncingTabBarSpacing,
              !adContainer.isHidden,
              tabBottomToAdTop.isActive,
              adContainer.frame.height > 0 else { return }

        isSyncingTabBarSpacing = true
        defer { isSyncingTabBarSpacing = false }

        tabController.view.layoutIfNeeded()

        let tabBar = tabController.tabBar
        guard !tabBar.isHidden,
              tabBar.bounds.height > 0,
              tabBar.frame.maxY > view.bounds.midY else { return }

        let currentGap = adContainer.frame.minY - visibleTabBarBottomInRoot()
        let delta = currentGap - Self.tabBarToAdSpacing
        guard abs(delta) > 0.5 else { return }

        let targetConstant = min(max(tabBottomToAdTop.constant + delta, -Self.tabBarToAdSpacing), tabBar.bounds.height)
        guard abs(targetConstant - tabBottomToAdTop.constant) > 0.5 else { return }

        tabBottomToAdTop.constant = targetConstant
        view.layoutIfNeeded()
        tabController.view.layoutIfNeeded()
    }

    /// Returns the visual bottom Y edge of the tab bar in `view` coordinates so floating
    /// iOS 26+ glass pills (`_UITabBarItemPlatterView`) and classic docked tab bars both keep
    /// an exact 4pt gap above `adContainer`.
    private func visibleTabBarBottomInRoot() -> CGFloat {
        let tabBar = tabController.tabBar
        let visibleMaxYInTabBar = tabBar.subviews
            .filter { !$0.isHidden && $0.alpha > 0.01 && $0.frame.height > 20 && $0.frame.width > 20 }
            .map { $0.frame.maxY }
            .max() ?? tabBar.bounds.height
        let clampedMaxY = min(max(visibleMaxYInTabBar, 0), tabBar.bounds.height)
        return tabBar.convert(CGPoint(x: 0, y: clampedMaxY), to: view).y
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    // MARK: - Layout

    private func embedTabController() {
        addChild(tabController)
        tabController.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tabController.view)

        tabBottomToViewBottom = tabController.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        tabBottomToViewBottom.priority = .defaultHigh
        NSLayoutConstraint.activate([
            tabController.view.topAnchor.constraint(equalTo: view.topAnchor),
            tabController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tabController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tabBottomToViewBottom
        ])
        tabController.didMove(toParent: self)
        
        tabController.delegate = self
        tabController.attachNavigationDelegates(self)
    }

    private func setupAdContainer() {
        adContainer.translatesAutoresizingMaskIntoConstraints = false
        adContainer.backgroundColor = .secondarySystemBackground
        adContainer.clipsToBounds = true
        adContainer.isHidden = true
        view.addSubview(adContainer)

        adHeightConstraint = adContainer.heightAnchor.constraint(equalToConstant: 0)
        tabBottomToAdTop = tabController.view.bottomAnchor.constraint(equalTo: adContainer.topAnchor)
        tabBottomToAdTop.priority = .required

        NSLayoutConstraint.activate([
            adContainer.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            adContainer.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            adContainer.bottomAnchor.constraint(equalTo: view.bottomAnchor), // Ignores safe area, anchored to superview bottom
            adHeightConstraint
        ])
    }

    // MARK: - Zero-Waste Waterfall Ad Loading

    private func loadBottomAdWaterfall() {
        if PremiumManager.shared.isPremium || !GoogleMobileAdsConsentManager.shared.canRequestAds {
            hideAd()
            return
        }
        guard !isRequestingBottomAd else { return }

        let rc = RemoteConfig.remoteConfig()
        let isBannerShow = rc.configValue(forKey: "main_banner_show").boolValue
        guard isBannerShow else {
            hideAd()
            return
        }

        isRequestingBottomAd = true

        let nativeID = (rc.configValue(forKey: "main_preload_native_id").stringValue ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if AdManager.isValidAdUnitID(nativeID) {
            AdManager.shared.requestOrReuseNativeAd(
                placementIdKey: "main_preload_native_id",
                toggleKey: "main_banner_show",
                fallbackPlacementIdKeys: ["sub_native_id"],
                requestKey: "root_bottom_native",
                owner: self,
                onReceive: { [weak self] nativeAd in
                    self?.isRequestingBottomAd = false
                    self?.displayNativeAd(nativeAd)
                },
                onFail: { [weak self] in
                    self?.fallbackToBannerPool()
                }
            )
            return
        }

        // Cross-reuse check: if an unused banner or native is already pooled from earlier screens, grab it immediately!
        if let pooledBanner = AdManager.shared.consumeAnyReadyBanner(preferredKey: "main_preload_banner_id", format: .adaptive, for: self) {
            isRequestingBottomAd = false
            displayBanner(pooledBanner)
            return
        }

        fallbackToBannerPool()
    }

    private func fallbackToBannerPool() {
        let rc = RemoteConfig.remoteConfig()
        let preloadBannerID = (rc.configValue(forKey: "main_preload_banner_id").stringValue ?? "")
        let mainBannerID = (rc.configValue(forKey: "main_banner_id").stringValue ?? "")
        let primaryKey = AdManager.isValidAdUnitID(preloadBannerID) ? "main_preload_banner_id" : "main_banner_id"
        let fallbacks = primaryKey == "main_preload_banner_id"
            ? ["main_banner_id", "common_banner_id"]
            : (AdManager.isValidAdUnitID(mainBannerID) ? ["common_banner_id"] : ["common_banner_id"])

        let width = view.bounds.width > 0 ? view.bounds.width : UIScreen.main.bounds.width
        AdManager.shared.requestOrReuseBanner(
            placementIdKey: primaryKey,
            toggleKey: "main_banner_show",
            fallbackPlacementIdKeys: fallbacks,
            format: .adaptive,
            width: width,
            owner: self,
            onReceive: { [weak self] banner in
                self?.isRequestingBottomAd = false
                self?.displayBanner(banner)
            },
            onFail: { [weak self] in
                self?.isRequestingBottomAd = false
                self?.hideAd()
            }
        )
    }

    private func displayNativeAd(_ nativeAd: NativeAd) {
        currentAdView?.removeFromSuperview()

        let placementKey = "main_preload_native_id"
        let source = nativeAd.responseInfo.loadedAdNetworkResponseInfo?.adSourceName
        let activeScreen = AdManager.screenName(from: self)
        nativeAd.paidEventHandler = { adValue in
            AdManager.shared.trackPaidAdValue(
                adValue,
                placementKey: placementKey,
                format: "native",
                adSource: source,
                screenName: activeScreen
            )
        }

        let nativeBannerView = CompactNativeAdBannerView()
        nativeBannerView.translatesAutoresizingMaskIntoConstraints = false
        nativeBannerView.populate(with: nativeAd)

        adContainer.addSubview(nativeBannerView)
        NSLayoutConstraint.activate([
            nativeBannerView.leadingAnchor.constraint(equalTo: adContainer.leadingAnchor),
            nativeBannerView.trailingAnchor.constraint(equalTo: adContainer.trailingAnchor),
            nativeBannerView.topAnchor.constraint(equalTo: adContainer.topAnchor),
            nativeBannerView.bottomAnchor.constraint(equalTo: adContainer.bottomAnchor)
        ])
        currentAdView = nativeBannerView
        showAd(withHeight: 90)
        AdManager.shared.noteRootBottomNativeDisplayed()
        if AdManager.shared.markNativeDisplayIfFirstTime(nativeAd, on: self) {
            AdManager.shared.logScreenDisplay(format: "NativeBanner", key: placementKey, on: self)
        }
    }

    private func displayBanner(_ banner: BannerView) {
        currentAdView?.removeFromSuperview()
        banner.removeFromSuperview()
        banner.rootViewController = self
        banner.translatesAutoresizingMaskIntoConstraints = false

        adContainer.addSubview(banner)
        NSLayoutConstraint.activate([
            banner.leadingAnchor.constraint(equalTo: adContainer.leadingAnchor),
            banner.trailingAnchor.constraint(equalTo: adContainer.trailingAnchor),
            banner.topAnchor.constraint(equalTo: adContainer.topAnchor),
            banner.heightAnchor.constraint(equalToConstant: banner.adSize.size.height)
        ])
        currentAdView = banner
        showAd(withHeight: banner.adSize.size.height)
        AdManager.shared.logScreenDisplay(format: "Banner", key: "main_banner_id", on: self)
    }

    // MARK: - Show / Hide

    private func setAdHidden(_ hidden: Bool) {
        let shouldHide = hidden || PremiumManager.shared.isPremium || currentAdView == nil

        if shouldHide {
            adContainer.isHidden = true
            tabBottomToAdTop?.isActive = false
            tabBottomToViewBottom?.isActive = true
        } else {
            adContainer.isHidden = false
            tabBottomToViewBottom?.isActive = false
            tabBottomToAdTop?.isActive = true
        }
    }

    private func showAd(withHeight height: CGFloat) {
        guard height > 0 else { return }
        adHeightConstraint.constant = height

        let currentNav = tabController.selectedViewController as? UINavigationController
        let topVC = currentNav?.topViewController ?? tabController.selectedViewController
        let isChildHidingBar = (topVC?.hidesBottomBarWhenPushed == true) || (currentNav != nil && topVC != currentNav?.viewControllers.first)

        setAdHidden(isChildHidingBar)
    }

    private func hideAd() {
        adHeightConstraint.constant = 0
        currentAdView?.removeFromSuperview()
        currentAdView = nil
        isRequestingBottomAd = false
        setAdHidden(true)
    }

    @objc private func handlePremiumStatusChanged() {
        DispatchQueue.main.async { [weak self] in
            (PremiumManager.shared.isPremium || !GoogleMobileAdsConsentManager.shared.canRequestAds) ? self?.hideAd() : self?.loadBottomAdWaterfall()
        }
    }
    
    @objc private func handleConsentStatusChanged() {
        DispatchQueue.main.async { [weak self] in
            if GoogleMobileAdsConsentManager.shared.canRequestAds && !PremiumManager.shared.isPremium {
                self?.loadBottomAdWaterfall()
            } else {
                self?.hideAd()
            }
        }
    }

    @objc private func handleRemoteConfigOrRescueAvailable() {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            guard self.currentAdView == nil, !self.isRequestingBottomAd,
                  !PremiumManager.shared.isPremium, GoogleMobileAdsConsentManager.shared.canRequestAds else { return }
            self.loadBottomAdWaterfall()
        }
    }
}

extension RootContainerVC: UINavigationControllerDelegate {
    func navigationController(_ navigationController: UINavigationController, willShow viewController: UIViewController, animated: Bool) {
        let isRootVC = (viewController == navigationController.viewControllers.first)
        let hidesBar = viewController.hidesBottomBarWhenPushed || !isRootVC

        // Hide main bottom ad immediately when pushing a subpage
        if hidesBar {
            setAdHidden(true)
        }
    }

    func navigationController(_ navigationController: UINavigationController, didShow viewController: UIViewController, animated: Bool) {
        let isRootVC = (viewController == navigationController.viewControllers.first)
        let hidesBar = viewController.hidesBottomBarWhenPushed || !isRootVC

        // Restore main bottom ad only AFTER pop transition is complete
        if !hidesBar {
            setAdHidden(false)
            if currentAdView == nil && !isRequestingBottomAd {
                loadBottomAdWaterfall()
            }
        }
    }
}

extension RootContainerVC: UITabBarControllerDelegate {
    func tabBarController(_ tabBarController: UITabBarController, didSelect viewController: UIViewController) {
        let currentNav = viewController as? UINavigationController
        let topVC = currentNav?.topViewController ?? viewController
        let isRoot = (topVC == currentNav?.viewControllers.first)
        let hidesBar = (topVC.hidesBottomBarWhenPushed == true) || !isRoot
        setAdHidden(hidesBar)
    }
}
