//
//  VideosInterstitialManager.swift
//  Cleanify
//

import UIKit

class VideosInterstitialManager: NSObject {
    static let shared = VideosInterstitialManager()
    
    override private init() {
        super.init()
    }
    
    func preloadInterstitialAd(originScreen: String = "Videos") {
        AdManager.shared.preloadInterstitial(
            placementIdKey: "sub_inter_id",
            toggleKey: "sub_inter_show",
            fallbackPlacementIdKey: "common_inter_id",
            originScreen: originScreen
        )
    }
    
    func showAdOnBack(from vc: UIViewController, dismissAction: @escaping () -> Void) {
        showAdIfAvailable(from: vc, placement: "videos_back", cooldownSeconds: 15.0, dismissAction: dismissAction)
    }
    
    func showAdIfAvailable(
        from vc: UIViewController,
        placement: String,
        cooldownSeconds: TimeInterval = 20.0,
        dismissAction: @escaping () -> Void
    ) {
        AdManager.shared.showActionInterstitial(
            placementIdKey: "sub_inter_id",
            toggleKey: "sub_inter_show",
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
