//
//  PhotosInterstitialManager.swift
//  Cleanify
//

import UIKit

class PhotosInterstitialManager: NSObject {
    static let shared = PhotosInterstitialManager()
    
    override private init() {
        super.init()
    }
    
    func preloadInterstitialAd(originScreen: String = "Photos") {
        AdManager.shared.preloadInterstitial(
            placementIdKey: "sub_inter_id",
            toggleKey: "sub_inter_show",
            fallbackPlacementIdKey: "common_inter_id",
            originScreen: originScreen
        )
    }
    
    func showAdOnBack(from vc: UIViewController, dismissAction: @escaping () -> Void) {
        showAdIfAvailable(
            from: vc,
            toggleKey: "sub_inter_show",
            placement: "photos_back",
            cooldownSeconds: 15.0,
            dismissAction: dismissAction
        )
    }
    
    func showAdIfAvailable(
        from vc: UIViewController,
        toggleKey: String = "sub_inter_show",
        placement: String,
        cooldownSeconds: TimeInterval = 20.0,
        dismissAction: @escaping () -> Void
    ) {
        AdManager.shared.showActionInterstitial(
            placementIdKey: "sub_inter_id",
            toggleKey: toggleKey,
            fallbackIDKeys: ["common_inter_id"],
            respectCooldown: true,
            cooldownSeconds: cooldownSeconds,
            from: vc,
            action: placement
        ) {
            dismissAction()
        }
    }
}
