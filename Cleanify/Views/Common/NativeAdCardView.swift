//
//  NativeAdCardView.swift
//  Cleanify
//
//  Medium Native Ad Card with MediaView, Icon, Headline, Body, Ad Badge, AdChoices, and CTA.
//

import UIKit
import GoogleMobileAds

final class NativeAdCardView: NativeAdView {
    
    private let adMediaView: MediaView = {
        let mv = MediaView()
        mv.contentMode = .scaleAspectFill
        mv.clipsToBounds = true
        mv.layer.cornerRadius = 10
        mv.backgroundColor = .tertiarySystemGroupedBackground
        mv.translatesAutoresizingMaskIntoConstraints = false
        return mv
    }()
    
    private let iconImageView: UIImageView = {
        let iv = UIImageView()
        iv.contentMode = .scaleAspectFill
        iv.layer.cornerRadius = 8
        iv.clipsToBounds = true
        iv.translatesAutoresizingMaskIntoConstraints = false
        return iv
    }()
    
    private let badgeLabel: UILabel = {
        let label = UILabel()
        label.text = L("common.ad_badge")
        label.font = .systemFont(ofSize: 10, weight: .bold)
        label.textColor = .white
        label.backgroundColor = .systemOrange
        label.textAlignment = .center
        label.layer.cornerRadius = 3
        label.clipsToBounds = true
        label.translatesAutoresizingMaskIntoConstraints = false
        return label
    }()
    
    private let headlineLabel: UILabel = {
        let label = UILabel()
        label.font = .systemFont(ofSize: 14, weight: .bold)
        label.textColor = .label
        label.numberOfLines = 1
        label.translatesAutoresizingMaskIntoConstraints = false
        return label
    }()
    
    private let bodyLabel: UILabel = {
        let label = UILabel()
        label.font = .systemFont(ofSize: 12, weight: .regular)
        label.textColor = .secondaryLabel
        label.numberOfLines = 2
        label.translatesAutoresizingMaskIntoConstraints = false
        return label
    }()
    
    private let ctaButton: UIButton = {
        let btn = UIButton(type: .system)
        btn.setTitleColor(.white, for: .normal)
        btn.titleLabel?.font = .systemFont(ofSize: 13, weight: .bold)
        btn.backgroundColor = UIColor(red: 37/255, green: 99/255, blue: 235/255, alpha: 1.0)
        btn.layer.cornerRadius = 10
        btn.isUserInteractionEnabled = false
        btn.translatesAutoresizingMaskIntoConstraints = false
        return btn
    }()
    
    private var mediaHeightConstraint: NSLayoutConstraint!
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        setupUI()
    }
    
    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupUI()
    }
    
    private func setupUI() {
        backgroundColor = .secondarySystemGroupedBackground
        layer.cornerRadius = 14
        clipsToBounds = true
        
        addSubview(adMediaView)
        addSubview(iconImageView)
        addSubview(badgeLabel)
        addSubview(headlineLabel)
        addSubview(bodyLabel)
        addSubview(ctaButton)
        
        self.mediaView = adMediaView
        self.iconView = iconImageView
        self.headlineView = headlineLabel
        self.bodyView = bodyLabel
        self.callToActionView = ctaButton
        
        mediaHeightConstraint = adMediaView.heightAnchor.constraint(equalToConstant: 108)
        adMediaView.setContentHuggingPriority(.required, for: .vertical)
        adMediaView.setContentCompressionResistancePriority(.required, for: .vertical)

        let tightBottom = iconImageView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -10)
        tightBottom.priority = UILayoutPriority(700)

        NSLayoutConstraint.activate([
            adMediaView.topAnchor.constraint(equalTo: topAnchor, constant: 8),
            adMediaView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            adMediaView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            mediaHeightConstraint,
            
            iconImageView.topAnchor.constraint(equalTo: adMediaView.bottomAnchor, constant: 8),
            iconImageView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            iconImageView.widthAnchor.constraint(equalToConstant: 40),
            iconImageView.heightAnchor.constraint(equalToConstant: 40),
            iconImageView.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor, constant: -8),
            tightBottom,
            
            badgeLabel.topAnchor.constraint(equalTo: iconImageView.topAnchor),
            badgeLabel.leadingAnchor.constraint(equalTo: iconImageView.trailingAnchor, constant: 8),
            badgeLabel.widthAnchor.constraint(equalToConstant: 22),
            badgeLabel.heightAnchor.constraint(equalToConstant: 15),
            
            headlineLabel.centerYAnchor.constraint(equalTo: badgeLabel.centerYAnchor),
            headlineLabel.leadingAnchor.constraint(equalTo: badgeLabel.trailingAnchor, constant: 6),
            headlineLabel.trailingAnchor.constraint(equalTo: ctaButton.leadingAnchor, constant: -8),
            
            bodyLabel.topAnchor.constraint(equalTo: headlineLabel.bottomAnchor, constant: 2),
            bodyLabel.leadingAnchor.constraint(equalTo: iconImageView.trailingAnchor, constant: 8),
            bodyLabel.trailingAnchor.constraint(equalTo: ctaButton.leadingAnchor, constant: -8),
            bodyLabel.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor, constant: -8),
            
            ctaButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            ctaButton.centerYAnchor.constraint(equalTo: iconImageView.centerYAnchor),
            ctaButton.widthAnchor.constraint(equalToConstant: 88),
            ctaButton.heightAnchor.constraint(equalToConstant: 34)
        ])
    }
    
    func populate(with nativeAd: NativeAd, compactMode: Bool = false, mediaHeight: CGFloat = 108) {
        mediaHeightConstraint.constant = compactMode ? 0 : mediaHeight
        adMediaView.isHidden = compactMode
        if !compactMode {
            adMediaView.mediaContent = nativeAd.mediaContent
        }
        
        if let icon = nativeAd.icon?.image {
            iconImageView.image = icon
            iconImageView.isHidden = false
        } else {
            iconImageView.image = UIImage(systemName: "sparkles.rectangle.stack")
            iconImageView.isHidden = false
        }
        
        headlineLabel.text = nativeAd.headline
        bodyLabel.text = nativeAd.body
        ctaButton.setTitle(nativeAd.callToAction ?? L("common.learn_more"), for: .normal)
        ctaButton.isHidden = (nativeAd.callToAction == nil)
        
        // Assign nativeAd LAST after all asset views are populated so viewability & clicks track cleanly
        self.nativeAd = nativeAd
    }
}

// MARK: - Shared Grid Collection View Cell for Native Ads
class NativeAdGridCollectionViewCell: UICollectionViewCell {
    let containerView = UIView()
    private var nativeAdHelper: SubNativeAdHelper?
    private var configuredIndexPath: IndexPath?
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        setupUI()
    }
    
    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupUI()
    }
    
    override func prepareForReuse() {
        super.prepareForReuse()
        nativeAdHelper = nil
        configuredIndexPath = nil
    }
    
    private func setupUI() {
        contentView.backgroundColor = .clear
        containerView.backgroundColor = .secondarySystemGroupedBackground
        containerView.layer.cornerRadius = 14
        containerView.clipsToBounds = true
        containerView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(containerView)
        
        NSLayoutConstraint.activate([
            containerView.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 4),
            containerView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 8),
            containerView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -8),
            containerView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -4)
        ])
    }
    
    func configure(
        viewController: UIViewController,
        indexPath: IndexPath,
        cachedAd: NativeAd?,
        analyticsPlacement: String,
        onAdLoaded: @escaping (NativeAd) -> Void,
        onAdFailed: @escaping () -> Void
    ) {
        if configuredIndexPath == indexPath, nativeAdHelper != nil {
            return
        }
        configuredIndexPath = indexPath
        
        let helper = SubNativeAdHelper(
            containerView: containerView,
            viewController: viewController,
            toggleKey: "sub_native_show",
            placementIdKey: "sub_native_id",
            analyticsPlacement: analyticsPlacement,
            requestKey: "sub_native_grid_\(analyticsPlacement)_\(indexPath.section)_\(indexPath.item)",
            defaultCardHeight: 180,
            compactMode: false
        )
        helper.onAdLoaded = { ad in
            onAdLoaded(ad)
        }
        helper.onAdFailed = {
            onAdFailed()
        }
        self.nativeAdHelper = helper
        
        if let cached = cachedAd {
            helper.displayCachedAd(cached)
        } else {
            helper.loadUsingCachedRemoteConfig(allowPreloaded: true)
        }
    }
}

