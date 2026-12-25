//
//  OnboardingTransitionHelper.swift
//  Cleanify
//

import UIKit

enum OnboardingTransitionHelper {

    static func pushRoot(from sourceVC: UIViewController, to nextVC: UIViewController) {
        let activeScene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        guard let window = sourceVC.view.window
            ?? activeScene?.windows.first(where: { $0.isKeyWindow })
            ?? activeScene?.windows.first else {
            return
        }

        let transition = CATransition()
        transition.duration = 0.28
        transition.type = .push
        transition.subtype = .fromRight
        transition.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        window.layer.add(transition, forKey: kCATransition)
        window.rootViewController = nextVC
    }

    static func styleBannerContainer(_ bannerContainerView: UIView, backgroundColor: UIColor = .systemBackground) {
        bannerContainerView.translatesAutoresizingMaskIntoConstraints = false
        bannerContainerView.backgroundColor = backgroundColor
        bannerContainerView.clipsToBounds = true
        bannerContainerView.isHidden = true

        let hairline = UIView()
        hairline.tag = 9999
        hairline.backgroundColor = UIColor.separator.withAlphaComponent(0.3)
        hairline.translatesAutoresizingMaskIntoConstraints = false
        bannerContainerView.addSubview(hairline)

        NSLayoutConstraint.activate([
            hairline.topAnchor.constraint(equalTo: bannerContainerView.topAnchor),
            hairline.leadingAnchor.constraint(equalTo: bannerContainerView.leadingAnchor),
            hairline.trailingAnchor.constraint(equalTo: bannerContainerView.trailingAnchor),
            hairline.heightAnchor.constraint(equalToConstant: 0.5)
        ])
    }
}
