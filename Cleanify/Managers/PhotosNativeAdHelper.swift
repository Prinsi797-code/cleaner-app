//
//  PhotosNativeAdHelper.swift
//  Cleanify
//

import UIKit
import GoogleMobileAds

final class PhotosNativeAdHelper: SubNativeAdHelper {
    
    init(containerView: UIView, viewController: UIViewController, heightConstraint: NSLayoutConstraint? = nil, requestKey: String? = nil) {
        super.init(
            containerView: containerView,
            viewController: viewController,
            heightConstraint: heightConstraint,
            toggleKey: "sub_native_show",
            placementIdKey: "sub_native_id",
            analyticsPlacement: "photos_grid",
            requestKey: requestKey,
            defaultCardHeight: 180,
            compactMode: false
        )
    }
}
