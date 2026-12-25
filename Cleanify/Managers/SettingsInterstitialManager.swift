//
//  SettingsInterstitialManager.swift
//  Cleanify
//

import UIKit

class SettingsInterstitialManager: NSObject {
    static let shared = SettingsInterstitialManager()
    
    override private init() {
        super.init()
    }
    
    func preloadInterstitialAd(originScreen: String = "Settings") {
        AdManager.shared.preloadInterstitial(
            placementIdKey: "common_inter_id",
            toggleKey: "common_inter_show",
            fallbackPlacementIdKey: "sub_inter_id",
            originScreen: originScreen
        )
    }
    
    func showAdOnBack(from vc: UIViewController, placement: String = "common_action", cooldownSeconds: TimeInterval = 20.0, dismissAction: @escaping () -> Void) {
        AdManager.shared.showActionInterstitial(
            placementIdKey: "common_inter_id",
            toggleKey: "common_inter_show",
            fallbackIDKeys: ["sub_inter_id"],
            respectCooldown: true,
            cooldownSeconds: cooldownSeconds,
            from: vc,
            action: placement
        ) {
            dismissAction()
        }
    }
}
