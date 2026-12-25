//
//  ScanViewController.swift
//  Cleanify
//
//  Created by Aniket Dhandhukiya on 14/07/26.
//

import UIKit
import Photos
import Contacts
import AudioToolbox
import FirebaseRemoteConfig

class ScanViewController: UIViewController {

    // Palette
    private let accentBlue = UIColor(red: 37/255, green: 99/255, blue: 235/255, alpha: 1.0)
    private let accentPurple = UIColor(red: 168/255, green: 85/255, blue: 247/255, alpha: 1.0)
    private let accentPink = UIColor(red: 236/255, green: 72/255, blue: 153/255, alpha: 1.0)
    private let accentOrange = UIColor(red: 251/255, green: 146/255, blue: 60/255, alpha: 1.0)
    private let accentGreen = UIColor(red: 52/255, green: 199/255, blue: 89/255, alpha: 1.0)

    // Scrollable Container for Small Screens Support
    private let scrollView = UIScrollView()
    private let contentView = UIView()

    // Title label
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()

    // Full-screen ambient background tint (remains on view level)
    private let backgroundGradientLayer = CAGradientLayer()

    // Concentric blue rings
    private let ringsContainerView = UIView()
    private let innerRingLayer = CAShapeLayer()
    private let middleRingLayer = CAShapeLayer()
    private let outerRingLayer = CAShapeLayer()

    // Original Large Scan Button (scaled up slightly)
    private let scanButton = UIButton(type: .custom)
    private let buttonGradientLayer = CAGradientLayer()
    
    // StackView inside button to center content perfectly in all states
    private let buttonStackView = UIStackView()
    private let scanIcon = UIImageView()
    private let scanTextLabel = UILabel()

    // Horizontal bottom metrics (revealed after scan)
    private let metricsStackView = UIStackView()
    private let usedMetric = MetricView(title: L("scan.metric_used"), color: UIColor(red: 37/255, green: 99/255, blue: 235/255, alpha: 1.0))
    private let availableMetric = MetricView(title: L("scan.metric_available"), color: UIColor(red: 52/255, green: 199/255, blue: 89/255, alpha: 1.0))
    private let reclaimableMetric = MetricView(title: L("scan.metric_reclaimable"), color: UIColor(red: 251/255, green: 146/255, blue: 60/255, alpha: 1.0))

    // Progress Ring overlay for active scanning state
    private let progressRing = CircularProgressView()
    private let statusStackView = UIStackView()
    private let shieldIcon = UIImageView()
    private let statusLabel = UILabel()

    // Scan results card (hidden until scan finishes)
    private let resultsContainer = UIStackView()
    private let scoreHeaderLabel = UILabel()
    private let cardsRow = UIStackView()

    private let photoResultCard = SubScoreCard(title: L("scan.card_photos"), score: "--", color: .systemGreen, icon: "photo.stack.fill")
    private let videoResultCard = SubScoreCard(title: L("scan.card_videos"), score: "--", color: .systemOrange, icon: "video.fill")
    private let contactResultCard = SubScoreCard(title: L("scan.card_contacts"), score: "--", color: .systemPurple, icon: "person.crop.circle.fill")

    private let quickToolsLabel = UILabel()
    private let quickToolsRow = UIStackView()
    private let swipeQuickCard = QuickToolCard(
        title: L("scan.tool_swipe_title"),
        subtitle: L("scan.tool_swipe_sub"),
        color: .systemPink,
        icon: "hand.draw.fill"
    )
    private let compressQuickCard = QuickToolCard(
        title: L("scan.tool_compress_title"),
        subtitle: L("scan.tool_compress_sub_empty"),
        color: .systemBlue,
        icon: "arrow.down.right.and.arrow.up.left.rectangle.fill"
    )

    private let scanAgainButton = UIButton(type: .system)
    
    // Swipe Feature Banner
    private let swipePromoBanner = SwipePromoBannerView()
    
    // Scanning-Time Native Ad
    private let scanNativeAdContainer = UIView()
    private var scanNativeAdHeightConstraint: NSLayoutConstraint!
    private var scanNativeAdHelper: SubNativeAdHelper?

    // State
    private var isScanning = false
    
    // Smooth Scan Progress State
    private var targetProgress: CGFloat = 0.0
    private var minTimeProgress: CGFloat = 0.0
    private var visualProgressTimer: Timer?
    private var visualProgress: CGFloat = 0.0
    private var lastHapticPercent: Int = -1
    private var lastHapticTime: TimeInterval = 0
    private let scanHapticGenerator = UIImpactFeedbackGenerator(style: .light)
    
    // Real Data Properties
    private var realHealthScore = 100
    
    private var ringsTopConstraint: NSLayoutConstraint!

    private var deviceName: String {
        return LocalizationManager.shared.localizedDeviceName()
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        setupTheme()
        setupUI()
        setupConstraints()
        resetToIdleState()
        
        // Data was loaded by SplashViewController before this screen appears
        let hasData = !PhotoScanManager.shared.allPhotos.isEmpty || !VideoScanManager.shared.allVideos.isEmpty || !ContactScanManager.shared.allContacts.isEmpty
        
        if hasData {
            showCachedResults()
        }
    }
    
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        startAuraRotation()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        backgroundGradientLayer.frame = view.bounds

        // Keep the button's gradient + shadow perfectly in sync with its actual bounds
        // so the fill and glow always stay a clean circle, even if layout changes.
        buttonGradientLayer.frame = scanButton.bounds
        buttonGradientLayer.cornerRadius = scanButton.bounds.width / 2
        scanButton.layer.shadowPath = UIBezierPath(ovalIn: scanButton.bounds).cgPath
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        self.navigationController?.setNavigationBarHidden(true, animated: animated)
        if targetProgress >= 1.0 {
            updateDashboardStats()
        }
    }


    private func setupTheme() {
        view.backgroundColor = .systemBackground

        backgroundGradientLayer.colors = [
            accentBlue.withAlphaComponent(0.10).cgColor,
            UIColor.systemBackground.cgColor
        ]
        backgroundGradientLayer.locations = [0, 0.55]
        view.layer.insertSublayer(backgroundGradientLayer, at: 0)
    }

    private func setupUI() {
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.contentInsetAdjustmentBehavior = .never
        view.addSubview(scrollView)

        contentView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(contentView)
        
        swipePromoBanner.translatesAutoresizingMaskIntoConstraints = false
        swipePromoBanner.isHidden = true
        swipePromoBanner.alpha = 0
        swipePromoBanner.delegate = self
        contentView.addSubview(swipePromoBanner)
        
        titleLabel.text = LF("scan.title", deviceName)
        
        titleLabel.font = UIFont.roundedFont(ofSize: 32, weight: .bold)
        titleLabel.textColor = .label
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(titleLabel)

        subtitleLabel.text = L("scan.subtitle")
        subtitleLabel.font = UIFont.roundedFont(ofSize: 15, weight: .medium)
        subtitleLabel.textColor = .secondaryLabel
        subtitleLabel.numberOfLines = 0
        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(subtitleLabel)

        setupRings()
        
        progressRing.translatesAutoresizingMaskIntoConstraints = false
        progressRing.strokeWidth = 12
        progressRing.trackColor = .systemGray6
        progressRing.progressColor = [accentBlue, accentPurple]
        progressRing.isHidden = true
        contentView.addSubview(progressRing)

                                
        scanButton.layer.cornerRadius = 90
        scanButton.clipsToBounds = false

        buttonGradientLayer.frame = CGRect(x: 0, y: 0, width: 180, height: 180)
        buttonGradientLayer.colors = [
            UIColor(red: 0.35, green: 0.65, blue: 1.0, alpha: 1.0).cgColor,
            UIColor(red: 0.1, green: 0.3, blue: 0.9, alpha: 1.0).cgColor
        ]
        buttonGradientLayer.locations = [0, 1]
        buttonGradientLayer.cornerRadius = 90
        buttonGradientLayer.masksToBounds = true // clip the fill into a clean circle
        scanButton.layer.insertSublayer(buttonGradientLayer, at: 0)

        // Button Shadow (glow) — shaped as a circle so the glow matches the button
        scanButton.layer.shadowColor = accentBlue.cgColor
        scanButton.layer.shadowOpacity = 0.6
        scanButton.layer.shadowOffset = CGSize(width: 0, height: 8)
        scanButton.layer.shadowRadius = 24
        scanButton.layer.shadowPath = UIBezierPath(
            ovalIn: CGRect(x: 0, y: 0, width: 180, height: 180)
        ).cgPath
        scanButton.translatesAutoresizingMaskIntoConstraints = false
        scanButton.addTarget(self, action: #selector(didTapScanButton), for: .touchUpInside)
        contentView.addSubview(scanButton)

        // Vertical stack view inside button to align icon and text correctly
        buttonStackView.axis = .vertical
        buttonStackView.alignment = .center
        buttonStackView.spacing = 10
        buttonStackView.isUserInteractionEnabled = false
        buttonStackView.translatesAutoresizingMaskIntoConstraints = false
        scanButton.addSubview(buttonStackView)

        // Inside button content
        scanIcon.image = UIImage(systemName: "viewfinder")
        scanIcon.tintColor = .white
        scanIcon.contentMode = .scaleAspectFit
        scanIcon.translatesAutoresizingMaskIntoConstraints = false
        buttonStackView.addArrangedSubview(scanIcon)

        scanTextLabel.textColor = .white
        scanTextLabel.textAlignment = .center
        scanTextLabel.numberOfLines = 0
        scanTextLabel.translatesAutoresizingMaskIntoConstraints = false
        buttonStackView.addArrangedSubview(scanTextLabel)

        // Bottom stats layout row (revealed after scan)
        metricsStackView.axis = .horizontal
        metricsStackView.spacing = 16
        metricsStackView.distribution = .fillEqually
        metricsStackView.translatesAutoresizingMaskIntoConstraints = false
        metricsStackView.isHidden = true
        metricsStackView.alpha = 0
        contentView.addSubview(metricsStackView)

        metricsStackView.addArrangedSubview(usedMetric)
        metricsStackView.addArrangedSubview(availableMetric)
        metricsStackView.addArrangedSubview(reclaimableMetric)

        // Scanning Status Logger
        statusStackView.axis = .horizontal
        statusStackView.spacing = 8
        statusStackView.alignment = .center
        statusStackView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(statusStackView)
        
        shieldIcon.image = UIImage(systemName: "checkmark.shield")
        shieldIcon.tintColor = accentBlue
        shieldIcon.contentMode = .scaleAspectFit
        shieldIcon.translatesAutoresizingMaskIntoConstraints = false
        statusStackView.addArrangedSubview(shieldIcon)
        
        statusLabel.text = LF("scan.status_idle", deviceName)
        statusLabel.textColor = .secondaryLabel
        statusLabel.font = UIFont.roundedFont(ofSize: 13, weight: .medium)
        statusLabel.textAlignment = .left
        statusLabel.numberOfLines = 0
        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        statusStackView.addArrangedSubview(statusLabel)
        
        // Scanning Native Ad Card
        scanNativeAdContainer.translatesAutoresizingMaskIntoConstraints = false
        scanNativeAdContainer.backgroundColor = .clear
        scanNativeAdContainer.clipsToBounds = true
        scanNativeAdContainer.isHidden = true
        contentView.addSubview(scanNativeAdContainer)

        // Results Card Row Setup
        resultsContainer.axis = .vertical
        resultsContainer.spacing = 16
        resultsContainer.alignment = .fill
        resultsContainer.translatesAutoresizingMaskIntoConstraints = false
        resultsContainer.isHidden = true
        resultsContainer.alpha = 0
        contentView.addSubview(resultsContainer)

        scoreHeaderLabel.text = LF("scan.storage_health_prefix", L("scan.health_optimal"))
        scoreHeaderLabel.font = UIFont.roundedFont(ofSize: 18, weight: .bold)
        scoreHeaderLabel.textColor = .label
        scoreHeaderLabel.textAlignment = .center
        resultsContainer.addArrangedSubview(scoreHeaderLabel)

        cardsRow.axis = .horizontal
        cardsRow.spacing = 12
        cardsRow.distribution = .fillEqually
        resultsContainer.addArrangedSubview(cardsRow)

        cardsRow.addArrangedSubview(photoResultCard)
        cardsRow.addArrangedSubview(videoResultCard)
        cardsRow.addArrangedSubview(contactResultCard)

        photoResultCard.addTarget(self, action: #selector(didTapPhotosCard), for: .touchUpInside)
        videoResultCard.addTarget(self, action: #selector(didTapVideosCard), for: .touchUpInside)
        contactResultCard.addTarget(self, action: #selector(didTapContactsCard), for: .touchUpInside)

        // Quick Tools Highlight Row (Swipe + Video Compress right in Results)
        let quickToolsSection = UIStackView()
        quickToolsSection.axis = .vertical
        quickToolsSection.spacing = 10
        quickToolsSection.alignment = .fill

        quickToolsLabel.text = L("scan.quick_tools_title")
        quickToolsLabel.font = UIFont.roundedFont(ofSize: 16, weight: .bold)
        quickToolsLabel.textColor = .label
        quickToolsLabel.textAlignment = .center
        quickToolsSection.addArrangedSubview(quickToolsLabel)

        quickToolsRow.axis = .horizontal
        quickToolsRow.spacing = 12
        quickToolsRow.distribution = .fillEqually
        quickToolsSection.addArrangedSubview(quickToolsRow)

        quickToolsRow.addArrangedSubview(swipeQuickCard)
        quickToolsRow.addArrangedSubview(compressQuickCard)

        resultsContainer.addArrangedSubview(quickToolsSection)
        resultsContainer.setCustomSpacing(20, after: cardsRow)

        swipeQuickCard.addTarget(self, action: #selector(didTapSwipeQuickCard), for: .touchUpInside)
        compressQuickCard.addTarget(self, action: #selector(didTapCompressQuickCard), for: .touchUpInside)

        // Scan again — filled pill button
        scanAgainButton.setTitle(L("scan.scan_again"), for: .normal)
        scanAgainButton.setTitleColor(.white, for: .normal)
        scanAgainButton.titleLabel?.font = UIFont.roundedFont(ofSize: 15, weight: .bold)
        scanAgainButton.backgroundColor = accentBlue
        scanAgainButton.layer.cornerRadius = 22
        scanAgainButton.contentEdgeInsets = UIEdgeInsets(top: 12, left: 28, bottom: 12, right: 28)
        scanAgainButton.translatesAutoresizingMaskIntoConstraints = false
        scanAgainButton.isHidden = true
        scanAgainButton.alpha = 0
        scanAgainButton.addTarget(self, action: #selector(didTapScanAgain), for: .touchUpInside)
        contentView.addSubview(scanAgainButton)
    }

    private func setupRings() {
        ringsContainerView.translatesAutoresizingMaskIntoConstraints = false
        ringsContainerView.isUserInteractionEnabled = false
        contentView.addSubview(ringsContainerView)
        
        let isSmallScreen = UIScreen.main.bounds.height < 750
        let idleTopGap: CGFloat = isSmallScreen ? 16 : (UIScreen.main.bounds.height < 820 ? 32 : 60)
        ringsTopConstraint = ringsContainerView.topAnchor.constraint(equalTo: subtitleLabel.bottomAnchor, constant: idleTopGap)
        ringsTopConstraint.isActive = true

        let center = CGPoint(x: 160, y: 160) // 320x320 container
        let layerFrame = CGRect(x: 0, y: 0, width: 320, height: 320)
        
        // Inner Ring
        let innerPath = UIBezierPath(arcCenter: center, radius: 100, startAngle: 0, endAngle: 2 * .pi, clockwise: true)
        innerRingLayer.path = innerPath.cgPath
        innerRingLayer.frame = layerFrame
        innerRingLayer.fillColor = UIColor.clear.cgColor
        innerRingLayer.strokeColor = accentBlue.cgColor
        innerRingLayer.lineWidth = 3
        innerRingLayer.shadowColor = accentBlue.cgColor
        innerRingLayer.shadowRadius = 8
        innerRingLayer.shadowOpacity = 0.9
        innerRingLayer.shadowOffset = .zero
        ringsContainerView.layer.addSublayer(innerRingLayer)
        
        
        let middlePath = UIBezierPath(arcCenter: center, radius: 112, startAngle: 0, endAngle: 2 * .pi, clockwise: true)
        middleRingLayer.path = middlePath.cgPath
        middleRingLayer.frame = layerFrame
        middleRingLayer.fillColor = UIColor.clear.cgColor
        middleRingLayer.strokeColor = accentBlue.withAlphaComponent(0.12).cgColor
        middleRingLayer.lineWidth = 12
        ringsContainerView.layer.addSublayer(middleRingLayer)
        
        
        let outerPath = UIBezierPath(arcCenter: center, radius: 132, startAngle: 0, endAngle: 2 * .pi, clockwise: true)
        outerRingLayer.path = outerPath.cgPath
        outerRingLayer.frame = layerFrame
        outerRingLayer.fillColor = UIColor.clear.cgColor
        outerRingLayer.strokeColor = accentBlue.withAlphaComponent(0.6).cgColor
        outerRingLayer.lineWidth = 2.5
        outerRingLayer.lineDashPattern = [2.5, 12]
        outerRingLayer.lineCap = .round
        ringsContainerView.layer.addSublayer(outerRingLayer)
    }

    private func setupConstraints() {
        scanNativeAdHeightConstraint = scanNativeAdContainer.heightAnchor.constraint(equalToConstant: 0)

        NSLayoutConstraint.activate([
            
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            
            contentView.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            contentView.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            contentView.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            contentView.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            contentView.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),

            titleLabel.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 16),
            titleLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 24),

            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 4),
            subtitleLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 24),
            subtitleLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),

            // Rings container
            ringsContainerView.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
            ringsContainerView.widthAnchor.constraint(equalToConstant: 320),
            ringsContainerView.heightAnchor.constraint(equalToConstant: 320),

            // Progress ring centered exactly over button
            progressRing.centerXAnchor.constraint(equalTo: ringsContainerView.centerXAnchor),
            progressRing.centerYAnchor.constraint(equalTo: ringsContainerView.centerYAnchor),
            progressRing.widthAnchor.constraint(equalToConstant: 240),
            progressRing.heightAnchor.constraint(equalToConstant: 240),

            // Main Button centered on ringsContainerView
            scanButton.centerXAnchor.constraint(equalTo: ringsContainerView.centerXAnchor),
            scanButton.centerYAnchor.constraint(equalTo: ringsContainerView.centerYAnchor),
            scanButton.widthAnchor.constraint(equalToConstant: 180),
            scanButton.heightAnchor.constraint(equalToConstant: 180),

            // Stack view centered inside the main button
            buttonStackView.centerXAnchor.constraint(equalTo: scanButton.centerXAnchor),
            buttonStackView.centerYAnchor.constraint(equalTo: scanButton.centerYAnchor),
            buttonStackView.leadingAnchor.constraint(equalTo: scanButton.leadingAnchor, constant: 12),
            buttonStackView.trailingAnchor.constraint(equalTo: scanButton.trailingAnchor, constant: -12),

            scanIcon.widthAnchor.constraint(equalToConstant: 28),
            scanIcon.heightAnchor.constraint(equalToConstant: 28),

            // Bottom Metrics stack row
            metricsStackView.topAnchor.constraint(equalTo: ringsContainerView.bottomAnchor, constant: 16),
            metricsStackView.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),

            statusStackView.topAnchor.constraint(equalTo: metricsStackView.bottomAnchor, constant: 16),
            statusStackView.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
            statusStackView.leadingAnchor.constraint(greaterThanOrEqualTo: contentView.leadingAnchor, constant: 24),
            statusStackView.trailingAnchor.constraint(lessThanOrEqualTo: contentView.trailingAnchor, constant: -24),

            scanNativeAdContainer.topAnchor.constraint(equalTo: statusStackView.bottomAnchor, constant: 14),
            scanNativeAdContainer.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 20),
            scanNativeAdContainer.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -20),
            scanNativeAdHeightConstraint,
            
            resultsContainer.topAnchor.constraint(equalTo: scanNativeAdContainer.bottomAnchor, constant: 12),
            resultsContainer.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 24),
            resultsContainer.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -24),

            photoResultCard.heightAnchor.constraint(equalToConstant: 108),
            swipeQuickCard.heightAnchor.constraint(equalToConstant: 100),

            // Scan again top constraint chained to resultsContainer, completing scroll height
            scanAgainButton.topAnchor.constraint(equalTo: resultsContainer.bottomAnchor, constant: 24),
            scanAgainButton.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
            
            // Promo Banner
            swipePromoBanner.topAnchor.constraint(equalTo: scanAgainButton.bottomAnchor, constant: 32),
            swipePromoBanner.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 24),
            swipePromoBanner.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -24),
            swipePromoBanner.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -200)
        ])
    }

    // MARK: - Restore State Setup
    private func resetToIdleState() {
        scanIcon.image = UIImage(systemName: "viewfinder")
        scanIcon.isHidden = false
        
        scanTextLabel.attributedText = nil
        scanTextLabel.text = LF("scan.button_idle", deviceName.uppercased())
        scanTextLabel.textColor = .white
        scanTextLabel.font = UIFont.roundedFont(ofSize: 16, weight: .bold)
        
        metricsStackView.isHidden = true
        metricsStackView.alpha = 0
        swipePromoBanner.isHidden = true
        swipePromoBanner.alpha = 0
        
        statusLabel.text = LF("scan.status_idle", deviceName)
        shieldIcon.isHidden = false
        
        let isSmallScreen = UIScreen.main.bounds.height < 750
        ringsTopConstraint.constant = isSmallScreen ? 16 : (UIScreen.main.bounds.height < 820 ? 32 : 60)
        scrollView.isScrollEnabled = isSmallScreen
        
        DispatchQueue.main.async { [weak self] in
            self?.startIdleBreathingAnimation()
        }
    }
    
    private func showCachedResults() {
        targetProgress = 1.0
        minTimeProgress = 1.0
        visualProgress = 1.0
        
        isScanning = false
        setAuraScanning(false)
        
        ringsTopConstraint.constant = 16
        scanButton.transform = .identity
        updateDashboardStats()
        statusLabel.text = L("scan.status_opt_completed")
        
        progressRing.isHidden = true
        scanIcon.isHidden = true
        scanTextLabel.isHidden = false
        shieldIcon.isHidden = true
        
        metricsStackView.isHidden = false
        resultsContainer.isHidden = false
        scanAgainButton.isHidden = false
        swipePromoBanner.isHidden = false
        
        metricsStackView.alpha = 1
        resultsContainer.alpha = 1
        scanAgainButton.alpha = 1
        swipePromoBanner.alpha = 1
        
        scrollView.isScrollEnabled = true
        scanButton.layer.removeAnimation(forKey: "pulse")
    }

    // MARK: - Rings animation

    private func startAuraRotation() {
        guard outerRingLayer.animation(forKey: "rotate") == nil else { return }
        let rotation = CABasicAnimation(keyPath: "transform.rotation.z")
        rotation.fromValue = 0
        rotation.toValue = CGFloat.pi * 2
        rotation.duration = 18
        rotation.repeatCount = .infinity
        outerRingLayer.add(rotation, forKey: "rotate")
        
        // Idle opacity
        ringsContainerView.alpha = 1.0
        innerRingLayer.opacity = 1.0
        middleRingLayer.opacity = 1.0
        outerRingLayer.opacity = 1.0
    }

    private func startIdleBreathingAnimation() {
        let breathe = CABasicAnimation(keyPath: "transform.scale")
        breathe.fromValue = 1.0
        breathe.toValue = 1.06
        breathe.duration = 1.0
        breathe.autoreverses = true
        breathe.repeatCount = .infinity
        breathe.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        
        innerRingLayer.add(breathe, forKey: "breathe")
        middleRingLayer.add(breathe, forKey: "breathe")
        
        let pulse = CABasicAnimation(keyPath: "transform.scale")
        pulse.fromValue = 1.0
        pulse.toValue = 1.06
        pulse.duration = 1.0
        pulse.autoreverses = true
        pulse.repeatCount = .infinity
        pulse.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        scanButton.layer.add(pulse, forKey: "idlePulse")
    }

    private func setAuraScanning(_ scanning: Bool) {
        UIView.animate(withDuration: 0.4) {
            // Smooth, slow rotation when scanning (not fast)
            self.outerRingLayer.speed = scanning ? 1.0 : 0.6
        }
    }

    private func stopIdleAnimations() {
        innerRingLayer.removeAnimation(forKey: "breathe")
        middleRingLayer.removeAnimation(forKey: "breathe")
        scanButton.layer.removeAnimation(forKey: "idlePulse")
    }

    @objc private func didTapScanButton() {
        guard !isScanning else { return }
        
        if !PremiumManager.shared.isPremium && RewardedAdManager.shared.isFeatureToggleEnabled("sub_scan_reward_show") {
            presentRewardedScanAlert(
                title: L("scan.prompt_title"),
                message: LF("scan.prompt_message", deviceName),
                watchTitle: L("scan.prompt_watch"),
                rewardType: "free_scan_with_ad"
            )
            return
        }
        
        // Premium users or fallback when rewarded scan toggle is off
        requestPermissionsAndStartScan()
    }
    
    private func presentRewardedScanAlert(title: String, message: String, watchTitle: String, rewardType: String) {
        let promptVC = SmartScanPromptViewController(
            title: title,
            message: message,
            watchTitle: watchTitle,
            onWatchAd: { [weak self] in
                guard let self = self else { return }
                RewardedAdManager.shared.presentWithLoadingIfNeeded(from: self, rewardType: rewardType) { granted in
                    if granted {
                        self.requestPermissionsAndStartScan()
                    } else {
                        let failAlert = UIAlertController(
                            title: L("common.ad_not_ready"),
                            message: L("common.ad_not_ready_moment"),
                            preferredStyle: .alert
                        )
                        failAlert.addAction(UIAlertAction(title: L("common.upgrade_premium"), style: .default, handler: { [weak self] _ in
                            self?.didTapPremium()
                        }))
                        failAlert.addAction(UIAlertAction(title: L("common.ok"), style: .cancel))
                        self.present(failAlert, animated: true)
                    }
                }
            },
            onUpgradePremium: { [weak self] in
                self?.didTapPremium()
            }
        )
        present(promptVC, animated: false)
    }
    
    private func requestPermissionsAndStartScan() {
        // Request Photo and Contact Access before scanning real database
        requestPermissionsIfNeeded { [weak self] _ in
            DispatchQueue.main.async {
                self?.startScanningFlow()
            }
        }
    }
    
    private func requestPermissionsIfNeeded(completion: @escaping (Bool) -> Void) {
        let photoStatus = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        let contactStatus = CNContactStore.authorizationStatus(for: .contacts)
        
        let group = DispatchGroup()
        
        if photoStatus == .notDetermined {
            group.enter()
            PHPhotoLibrary.requestAuthorization(for: .readWrite) { _ in
                group.leave()
            }
        }
        
        if contactStatus == .notDetermined {
            group.enter()
            CNContactStore().requestAccess(for: .contacts) { _, _ in
                group.leave()
            }
        }
        
        group.notify(queue: .main) {
            completion(true)
        }
    }

    private func startScanningFlow() {
        isScanning = true
        targetProgress = 0.0
        minTimeProgress = 0.0
        visualProgress = 0.0
        lastHapticPercent = -1
        lastHapticTime = CACurrentMediaTime()
        scanHapticGenerator.prepare()
        
        stopIdleAnimations()
        setAuraScanning(true)
        
        scrollView.isScrollEnabled = true
        
        // Remove pulse animation if present
        scanButton.layer.removeAnimation(forKey: "pulse")

        scanIcon.isHidden = true // hide the sparkles icon to focus on visual progress
        
        let isSmallScreen = UIScreen.main.bounds.height < 750
        ringsTopConstraint.constant = isSmallScreen ? 12 : (UIScreen.main.bounds.height < 820 ? 24 : 40)
        scrollView.setContentOffset(.zero, animated: true)
        
        // Load scanning-time Native Ad (sub_scan_native_show -> sub_native_id)
        loadScanningNativeAd(isSmallScreen: isSmallScreen)
        if AdManager.shared.isToggleEnabled("sub_scan_inter_show") {
            PhotosInterstitialManager.shared.preloadInterstitialAd(originScreen: "Scan")
        }
        
        UIView.animate(withDuration: 0.4, delay: 0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0.5, options: .curveEaseOut, animations: {
            self.scanButton.transform = CGAffineTransform(scaleX: 0.94, y: 0.94)
            self.view.layoutIfNeeded()
        })

        progressRing.alpha = 1.0
        progressRing.isHidden = false
        progressRing.setProgress(0.0, animated: false)

        metricsStackView.isHidden = true
        metricsStackView.alpha = 0
        resultsContainer.isHidden = true
        resultsContainer.alpha = 0
        scanAgainButton.isHidden = true
        scanAgainButton.alpha = 0
        swipePromoBanner.isHidden = true
        swipePromoBanner.alpha = 0
        
        // Initial soft target to kick off smooth progress immediately
        targetProgress = 0.08
        
        // Liquid smooth 30 FPS timer — updates ring directly without CoreAnimation stutter
        let timer = Timer(timeInterval: 0.033, repeats: true) { [weak self] timer in
            guard let self = self else { return }
            
            if self.targetProgress >= 1.0 {
                // Background scans have completed! Finish smoothly to 100%
                let diff = 1.0 - self.visualProgress
                if diff <= 0.008 {
                    self.visualProgress = 1.0
                } else {
                    // Smoothly close the remaining distance (approx 0.3-0.5s to hit 100%)
                    let step = max(0.004, diff * 0.16)
                    self.visualProgress = min(1.0, self.visualProgress + step)
                }
            } else {
                // Background scans are actively running — cap visual progress at 95%
                // so user NEVER sits at 99% while background tasks are still working
                let maxRunningProgress: CGFloat = 0.95
                let effectiveTarget = min(maxRunningProgress, self.targetProgress)
                let diff = effectiveTarget - self.visualProgress
                
                var step: CGFloat = 0.0
                if diff > 0.001 {
                    step = min(0.005, max(0.0015, diff * 0.06))
                } else if self.visualProgress < maxRunningProgress {
                    // Keep ring alive with a subtle crawl so it never looks frozen
                    step = 0.0006
                }
                self.visualProgress = min(maxRunningProgress, self.visualProgress + step)
            }
            
            let currentPercent = min(100, Int(self.visualProgress * 100))
            
            // Update the circular progress ring directly on each timer frame (animated: false prevents CABasicAnimation stutter)
            self.progressRing.setProgress(self.visualProgress, animated: false)
            
            // Rhythmic haptic: synchronized with percentage advances with minimum 160ms spacing
            let now = CACurrentMediaTime()
            if currentPercent >= self.lastHapticPercent + 2 && currentPercent < 100 && (now - self.lastHapticTime) >= 0.16 {
                self.lastHapticPercent = currentPercent
                self.lastHapticTime = now
                self.scanHapticGenerator.prepare()
                self.scanHapticGenerator.impactOccurred(intensity: 0.5)
            }
            
            if self.visualProgress >= 1.0 {
                self.visualProgress = 1.0
                timer.invalidate()
                self.visualProgressTimer = nil
                
                // Explicitly fill ring to 100%
                self.progressRing.setProgress(1.0, animated: false)
                
                // Display 100% COMPLETED clearly so the user sees the final milestone
                let combined = NSMutableAttributedString()
                combined.append(NSAttributedString(string: "100%\n", attributes: [
                    .font: UIFont.roundedFont(ofSize: 34, weight: .bold),
                    .foregroundColor: UIColor.white
                ]))
                combined.append(NSAttributedString(string: L("scan.completed_badge"), attributes: [
                    .font: UIFont.roundedFont(ofSize: 11, weight: .bold),
                    .foregroundColor: self.accentGreen
                ]))
                self.scanTextLabel.attributedText = combined
                self.statusLabel.text = L("scan.status_completed")
                
                // Crisp success completion haptic
                let notificationGenerator = UINotificationFeedbackGenerator()
                notificationGenerator.prepare()
                notificationGenerator.notificationOccurred(.success)
                
                // Stay at 100% for 0.6s so user sees the milestone, show interstitial if configured, then reveal results
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
                    guard let self = self else { return }
                    PhotosInterstitialManager.shared.showAdIfAvailable(
                        from: self,
                        toggleKey: "sub_scan_inter_show",
                        placement: "scan_complete",
                        cooldownSeconds: 15.0
                    ) { [weak self] in
                        self?.completeScanningFlow()
                    }
                }
            } else {
                // Attributed string showing visual percentage inside button
                let percentText = "\(currentPercent)%"
                let combined = NSMutableAttributedString()
                combined.append(NSAttributedString(string: "\(percentText)\n", attributes: [
                    .font: UIFont.roundedFont(ofSize: 34, weight: .bold),
                    .foregroundColor: UIColor.white
                ]))
                combined.append(NSAttributedString(string: L("scan.scanning_badge"), attributes: [
                    .font: UIFont.roundedFont(ofSize: 11, weight: .bold),
                    .foregroundColor: UIColor.white.withAlphaComponent(0.7)
                ]))
                self.scanTextLabel.attributedText = combined
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.visualProgressTimer = timer

        // Trigger real scanner tasks in background
        PhotoScanManager.shared.scanPhotoLibrary(progressHandler: { [weak self] msg, prog in
            DispatchQueue.main.async {
                self?.targetProgress = max(self?.targetProgress ?? 0, 0.05 + CGFloat(prog) * 0.65)
                self?.statusLabel.text = msg
            }
        }, completion: { [weak self] in
            guard let self = self else { return }
            VideoScanManager.shared.scanVideoLibrary(progressHandler: { [weak self] msg, prog in
                DispatchQueue.main.async {
                    self?.targetProgress = max(self?.targetProgress ?? 0, 0.70 + CGFloat(prog) * 0.18)
                    self?.statusLabel.text = msg
                }
            }, completion: { [weak self] in
                guard let self = self else { return }
                ContactScanManager.shared.scanContacts(progressHandler: { [weak self] msg, prog in
                    DispatchQueue.main.async {
                        self?.targetProgress = max(self?.targetProgress ?? 0, 0.88 + CGFloat(prog) * 0.10)
                        self?.statusLabel.text = msg
                    }
                }, completion: { [weak self] in
                    // Save to disk asynchronously so we never hitch or freeze the UI thread
                    DispatchQueue.global(qos: .utility).async {
                        PhotoScanManager.shared.saveToDisk()
                        VideoScanManager.shared.saveToDisk()
                        ContactScanManager.shared.saveToDisk()
                    }
                    DispatchQueue.main.async {
                        self?.targetProgress = 1.0
                        self?.statusLabel.text = L("scan.status_finalizing")
                    }
                })
            })
        })
    }

    private func updateDashboardStats() {
        let stats = StorageManager.shared.getFormattedStats()
        let diskBytes = StorageManager.shared.getDiskSpaceBytes()
        
        // Calculate total items to clean
        let duplicatesPhotosCount = PhotoScanManager.shared.duplicateGroups.flatMap({ $0.assets }).count + PhotoScanManager.shared.similarGroups.flatMap({ $0.assets }).count + PhotoScanManager.shared.screenshots.count + PhotoScanManager.shared.burstPhotos.count + PhotoScanManager.shared.blurryPhotos.count
        let totalVideosCount = VideoScanManager.shared.allVideos.count
        let duplicatesContactsCount = ContactScanManager.shared.duplicateNameGroups.flatMap({ $0.contacts }).count + ContactScanManager.shared.duplicatePhoneGroups.flatMap({ $0.contacts }).count + ContactScanManager.shared.incompleteContactsList.count
        
        // Update cards with real data numbers
        photoResultCard.setScore("\(duplicatesPhotosCount)")
        videoResultCard.setScore("\(totalVideosCount)")
        contactResultCard.setScore("\(duplicatesContactsCount)")

        let compressCandidates = VideoScanManager.shared.allVideos.filter {
            let size = VideoScanManager.shared.videoSizes[$0.localIdentifier] ?? 0
            return size >= 50 * 1024 * 1024 && !VideoCompressionManager.shared.isCompressed(assetId: $0.localIdentifier)
        }.count
        let compressSubtitle = compressCandidates > 0
            ? LF("scan.tool_compress_sub_count", compressCandidates)
            : L("scan.tool_compress_sub_empty")
        compressQuickCard.setSubtitle(compressSubtitle)

        // Calculate Cleanable Reclaimable sizes in bytes (approximate)
        let reclaimablePhotoBytes = Int64(duplicatesPhotosCount) * 3_000_000 // 3MB average
        var reclaimableVideoBytes: Int64 = 0
        for asset in VideoScanManager.shared.largeVideos {
            reclaimableVideoBytes += VideoScanManager.shared.videoSizes[asset.localIdentifier] ?? 0
        }
        let totalReclaimableBytes = reclaimablePhotoBytes + reclaimableVideoBytes
        let reclaimableString = formatGB(totalReclaimableBytes)
        
        // Set storage info inside the center of the circle
        let combined = NSMutableAttributedString()
        combined.append(NSAttributedString(string: "\(stats.used)\n", attributes: [
            .font: UIFont.roundedFont(ofSize: 26, weight: .bold),
            .foregroundColor: UIColor.white
        ]))
        combined.append(NSAttributedString(string: LF("scan.used_of_total", stats.total) + "\n", attributes: [
            .font: UIFont.roundedFont(ofSize: 13, weight: .medium),
            .foregroundColor: UIColor.white.withAlphaComponent(0.7)
        ]))
        combined.append(NSAttributedString(string: LF("scan.percent_used", Int(stats.percentUsed * 100)), attributes: [
            .font: UIFont.roundedFont(ofSize: 12, weight: .bold),
            .foregroundColor: accentGreen
        ]))

        // Set metrics values below the circle
        usedMetric.setValue(formatGB(diskBytes.used - totalReclaimableBytes))
        availableMetric.setValue(stats.free)
        reclaimableMetric.setValue(reclaimableString)
        
        // Dynamic health score logic based on percent usage
        if stats.percentUsed < 0.60 {
            realHealthScore = 96
        } else if stats.percentUsed < 0.80 {
            realHealthScore = 84
        } else if stats.percentUsed < 0.92 {
            realHealthScore = 71
        } else {
            realHealthScore = 48
        }

        scanTextLabel.attributedText = combined
        let cardText = self.realHealthScore > 80 ? L("scan.health_optimal") : (self.realHealthScore > 60 ? L("scan.health_good") : L("scan.health_needs_review"))
        self.scoreHeaderLabel.text = LF("scan.storage_health_prefix", cardText)
    }

    private func loadScanningNativeAd(isSmallScreen: Bool) {
        scanNativeAdHelper?.collapse()
        let helper = SubNativeAdHelper(
            containerView: scanNativeAdContainer,
            viewController: self,
            heightConstraint: scanNativeAdHeightConstraint,
            toggleKey: "sub_scan_native_show",
            placementIdKey: "sub_native_id",
            analyticsPlacement: "scan_scanning",
            requestKey: "sub_native_scan",
            defaultCardHeight: isSmallScreen ? 96 : 180,
            compactMode: isSmallScreen
        )
        helper.onAdLoaded = { [weak self] _ in
            UIView.animate(withDuration: 0.25) {
                self?.view.layoutIfNeeded()
            }
        }
        self.scanNativeAdHelper = helper
        helper.fetchRemoteConfigAndLoadNativeAd(allowPreloaded: true)
    }

    private func completeScanningFlow() {
        isScanning = false
        setAuraScanning(false)
        scanNativeAdHelper?.collapse()
        scanNativeAdHelper = nil
        
        ringsTopConstraint.constant = 16
        UIView.animate(withDuration: 0.5, delay: 0.0, usingSpringWithDamping: 0.85, initialSpringVelocity: 0.3, options: .curveEaseOut, animations: {
            self.scanButton.transform = .identity
            self.updateDashboardStats()
            self.statusLabel.text = L("scan.status_opt_completed")
            self.progressRing.alpha = 0
            
            self.scanIcon.isHidden = true
            self.scanTextLabel.isHidden = false
            
            self.view.layoutIfNeeded()
            
            // Fade-in the bottom metrics section
            self.metricsStackView.isHidden = false
            self.metricsStackView.alpha = 1
        }, completion: { [weak self] _ in
            self?.progressRing.isHidden = true
            self?.progressRing.alpha = 1.0
            self?.revealResults()
            self?.startPulsingAnimation()
        })
    }

    private func formatGB(_ bytes: Int64) -> String {
        let gb = Double(bytes) / 1_073_741_824.0
        return String(format: "%.2f GB", gb)
    }

    private func startPulsingAnimation() {
        let pulse = CABasicAnimation(keyPath: "transform.scale")
        pulse.duration = 1.8
        pulse.fromValue = 1.0
        pulse.toValue = 1.04
        pulse.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        pulse.autoreverses = true
        pulse.repeatCount = .infinity
        scanButton.layer.add(pulse, forKey: "pulse")
    }

    private func revealResults() {
        resultsContainer.isHidden = false
        resultsContainer.transform = CGAffineTransform(translationX: 0, y: 16)
        resultsContainer.alpha = 0
        scanAgainButton.isHidden = false
        swipePromoBanner.isHidden = false
        
        scrollView.isScrollEnabled = true

        UIView.animate(withDuration: 0.5, delay: 0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0.4, options: [], animations: {
            self.resultsContainer.alpha = 1
            self.resultsContainer.transform = .identity
        })

        UIView.animate(withDuration: 0.4, delay: 0.15, options: [], animations: {
            self.scanAgainButton.alpha = 1
            self.swipePromoBanner.alpha = 1
        })
    }

    @objc private func didTapScanAgain() {
        didTapScanButton()
    }

    // MARK: - Sub Score Card Redirections
    @objc private func didTapPhotosCard() {
        tabBarController?.selectedIndex = 1
    }

    @objc private func didTapVideosCard() {
        tabBarController?.selectedIndex = 2
    }

    @objc private func didTapContactsCard() {
        tabBarController?.selectedIndex = 3
    }
    
    @objc private func didTapSwipeQuickCard() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        AnalyticsManager.shared.logEvent("scan_quick_swipe_tapped")
        didTapTryNow()
    }
    
    @objc private func didTapCompressQuickCard() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        AnalyticsManager.shared.logEvent("scan_quick_compress_tapped")
        let compressorVC = VideoCompressorListViewController()
        compressorVC.hidesBottomBarWhenPushed = true
        navigationController?.pushViewController(compressorVC, animated: true)
    }
    
    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if traitCollection.hasDifferentColorAppearance(comparedTo: previousTraitCollection) {
            backgroundGradientLayer.colors = [
                accentBlue.withAlphaComponent(0.10).cgColor,
                UIColor.systemBackground.cgColor
            ]
            buttonGradientLayer.colors = [
                UIColor(red: 0.35, green: 0.65, blue: 1.0, alpha: 1.0).cgColor,
                UIColor(red: 0.1, green: 0.3, blue: 0.9, alpha: 1.0).cgColor
            ]
            scanButton.layer.shadowColor = accentBlue.cgColor
        }
    }
}

// MARK: - Metric View Component
class MetricView: UIView {
    
    private let valueLabel = UILabel()
    private let titleLabel = UILabel()
    
    init(title: String, color: UIColor) {
        super.init(frame: .zero)
        setup(title: title, color: color)
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    private func setup(title: String, color: UIColor) {
        let container = UIStackView()
        container.axis = .vertical
        container.alignment = .center
        container.spacing = 2
        container.translatesAutoresizingMaskIntoConstraints = false
        addSubview(container)
        
        valueLabel.text = "--"
        valueLabel.textColor = color
        valueLabel.font = UIFont.roundedFont(ofSize: 14, weight: .bold)
        container.addArrangedSubview(valueLabel)
        
        titleLabel.text = title
        titleLabel.textColor = .secondaryLabel
        titleLabel.font = UIFont.roundedFont(ofSize: 11, weight: .medium)
        container.addArrangedSubview(titleLabel)
        
        NSLayoutConstraint.activate([
            container.topAnchor.constraint(equalTo: topAnchor),
            container.leadingAnchor.constraint(equalTo: leadingAnchor),
            container.trailingAnchor.constraint(equalTo: trailingAnchor),
            container.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }
    
    func setValue(_ value: String) {
        valueLabel.text = value
    }
}

// MARK: - SubScoreCard Component
class SubScoreCard: UIControl {

    private let iconBackground = UIView()
    private let iconView = UIImageView()
    private let titleLabel = UILabel()
    private let scoreLabel = UILabel()
    private let detailLabel = UILabel()

    init(title: String, score: String, color: UIColor, icon: String) {
        super.init(frame: .zero)
        setup(title: title, score: score, color: color, icon: icon)
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    private func setup(title: String, score: String, color: UIColor, icon: String) {
        backgroundColor = .secondarySystemBackground
        layer.cornerRadius = 18
        layer.borderWidth = 1.0
        layer.borderColor = UIColor.systemGray4.withAlphaComponent(0.15).cgColor
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.06
        layer.shadowRadius = 8
        layer.shadowOffset = CGSize(width: 0, height: 4)
        translatesAutoresizingMaskIntoConstraints = false

        iconBackground.backgroundColor = color.withAlphaComponent(0.15)
        iconBackground.layer.cornerRadius = 14
        iconBackground.isUserInteractionEnabled = false
        iconBackground.translatesAutoresizingMaskIntoConstraints = false
        addSubview(iconBackground)

        iconView.image = UIImage(systemName: icon)
        iconView.tintColor = color
        iconView.contentMode = .scaleAspectFit
        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconBackground.addSubview(iconView)

        titleLabel.text = title
        titleLabel.font = UIFont.roundedFont(ofSize: 12, weight: .bold)
        titleLabel.textColor = .secondaryLabel
        titleLabel.textAlignment = .center
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(titleLabel)

        scoreLabel.text = score
        scoreLabel.textColor = color
        scoreLabel.font = UIFont.roundedFont(ofSize: 22, weight: .bold)
        scoreLabel.textAlignment = .center
        scoreLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(scoreLabel)

        detailLabel.text = L("common.details_arrow")
        detailLabel.font = UIFont.roundedFont(ofSize: 10, weight: .bold)
        detailLabel.textColor = .link
        detailLabel.textAlignment = .center
        detailLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(detailLabel)

        NSLayoutConstraint.activate([
            iconBackground.topAnchor.constraint(equalTo: topAnchor, constant: 10),
            iconBackground.centerXAnchor.constraint(equalTo: centerXAnchor),
            iconBackground.widthAnchor.constraint(equalToConstant: 28),
            iconBackground.heightAnchor.constraint(equalToConstant: 28),

            iconView.centerXAnchor.constraint(equalTo: iconBackground.centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: iconBackground.centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 15),
            iconView.heightAnchor.constraint(equalToConstant: 15),

            titleLabel.topAnchor.constraint(equalTo: iconBackground.bottomAnchor, constant: 4),
            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6),
            titleLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),

            scoreLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 2),
            scoreLabel.centerXAnchor.constraint(equalTo: centerXAnchor),

            detailLabel.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -10),
            detailLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6),
            detailLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6)
        ])
    }
        
    func setScore(_ score: String) {
        scoreLabel.text = score
    }

    override var isHighlighted: Bool {
        didSet {
            UIView.animate(withDuration: 0.1) {
                self.alpha = self.isHighlighted ? 0.75 : 1.0
                self.transform = self.isHighlighted ? CGAffineTransform(scaleX: 0.97, y: 0.97) : .identity
            }
        }
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if traitCollection.hasDifferentColorAppearance(comparedTo: previousTraitCollection) {
            layer.borderColor = UIColor.systemGray4.withAlphaComponent(0.15).cgColor
            layer.shadowColor = UIColor.black.cgColor
        }
    }
}

extension ScanViewController: SwipePromoBannerDelegate {
    func didTapTryNow() {
        let isSwipeAdModeEnabled = RemoteConfig.remoteConfig().configValue(forKey: "sub_swipe_reward_show").boolValue
        if !PremiumManager.shared.isPremium && !isSwipeAdModeEnabled {
            if #available(iOS 15.0, *) {
                let paywallVC = PaywallViewController()
                paywallVC.source = "scan_swipe_banner"
                paywallVC.modalPresentationStyle = .fullScreen
                present(paywallVC, animated: true)
            }
            return
        }
        let swipeVC = SwipePhotosViewController()
        swipeVC.hidesBottomBarWhenPushed = true
        if let nav = navigationController {
            nav.pushViewController(swipeVC, animated: true)
        } else {
            swipeVC.modalPresentationStyle = .fullScreen
            present(swipeVC, animated: true, completion: nil)
        }
    }
    
    @objc private func didTapPremium() {
        if #available(iOS 15.0, *) {
            let paywallVC = PaywallViewController()
            paywallVC.source = "scan_premium_button"
            paywallVC.modalPresentationStyle = .fullScreen
            present(paywallVC, animated: true)
        }
    }
}

// MARK: - Rounded font helper
extension UIFont {
    static func roundedFont(ofSize size: CGFloat, weight: UIFont.Weight) -> UIFont {
        let systemFont = UIFont.systemFont(ofSize: size, weight: weight)
        guard let descriptor = systemFont.fontDescriptor.withDesign(.rounded) else { return systemFont }
        return UIFont(descriptor: descriptor, size: size)
    }
}

// MARK: - Quick Tool Highlight Card
final class QuickToolCard: UIControl {
    private let iconBox = UIView()
    private let iconView = UIImageView()
    private let chevronBadge = UIView()
    private let chevronView = UIImageView()
    private let textStack = UIStackView()
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()

    init(title: String, subtitle: String, color: UIColor, icon: String) {
        super.init(frame: .zero)
        backgroundColor = .secondarySystemBackground
        layer.cornerRadius = 18
        layer.cornerCurve = .continuous
        layer.borderWidth = 1.0
        layer.borderColor = UIColor.systemGray4.withAlphaComponent(0.15).cgColor
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.06
        layer.shadowOffset = CGSize(width: 0, height: 4)
        layer.shadowRadius = 8

        iconBox.backgroundColor = color.withAlphaComponent(0.15)
        iconBox.layer.cornerRadius = 10
        iconBox.isUserInteractionEnabled = false
        iconBox.translatesAutoresizingMaskIntoConstraints = false
        addSubview(iconBox)

        let iconCfg = UIImage.SymbolConfiguration(pointSize: 16, weight: .semibold)
        iconView.image = UIImage(systemName: icon, withConfiguration: iconCfg)
        iconView.tintColor = color
        iconView.contentMode = .scaleAspectFit
        iconView.isUserInteractionEnabled = false
        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconBox.addSubview(iconView)

        chevronBadge.backgroundColor = color.withAlphaComponent(0.12)
        chevronBadge.layer.cornerRadius = 12
        chevronBadge.isUserInteractionEnabled = false
        chevronBadge.translatesAutoresizingMaskIntoConstraints = false
        addSubview(chevronBadge)

        let chevronCfg = UIImage.SymbolConfiguration(pointSize: 10, weight: .bold)
        chevronView.image = UIImage(systemName: "chevron.right", withConfiguration: chevronCfg)
        chevronView.tintColor = color
        chevronView.contentMode = .scaleAspectFit
        chevronView.isUserInteractionEnabled = false
        chevronView.translatesAutoresizingMaskIntoConstraints = false
        chevronBadge.addSubview(chevronView)

        textStack.axis = .vertical
        textStack.spacing = 2
        textStack.alignment = .leading
        textStack.isUserInteractionEnabled = false
        textStack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(textStack)

        titleLabel.text = title
        titleLabel.font = UIFont.roundedFont(ofSize: 15, weight: .bold)
        titleLabel.textColor = .label
        titleLabel.numberOfLines = 1
        titleLabel.adjustsFontSizeToFitWidth = true
        titleLabel.minimumScaleFactor = 0.78
        textStack.addArrangedSubview(titleLabel)

        subtitleLabel.text = subtitle
        subtitleLabel.font = UIFont.roundedFont(ofSize: 12, weight: .medium)
        subtitleLabel.textColor = .secondaryLabel
        subtitleLabel.numberOfLines = 1
        subtitleLabel.adjustsFontSizeToFitWidth = true
        subtitleLabel.minimumScaleFactor = 0.8
        textStack.addArrangedSubview(subtitleLabel)

        NSLayoutConstraint.activate([
            iconBox.topAnchor.constraint(equalTo: topAnchor, constant: 12),
            iconBox.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            iconBox.widthAnchor.constraint(equalToConstant: 34),
            iconBox.heightAnchor.constraint(equalToConstant: 34),

            iconView.centerXAnchor.constraint(equalTo: iconBox.centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: iconBox.centerYAnchor),

            chevronBadge.centerYAnchor.constraint(equalTo: iconBox.centerYAnchor),
            chevronBadge.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            chevronBadge.widthAnchor.constraint(equalToConstant: 24),
            chevronBadge.heightAnchor.constraint(equalToConstant: 24),

            chevronView.centerXAnchor.constraint(equalTo: chevronBadge.centerXAnchor),
            chevronView.centerYAnchor.constraint(equalTo: chevronBadge.centerYAnchor),

            textStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            textStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            textStack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -12)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setSubtitle(_ text: String) {
        subtitleLabel.text = text
    }

    override var isHighlighted: Bool {
        didSet {
            UIView.animate(withDuration: 0.1) {
                self.alpha = self.isHighlighted ? 0.75 : 1.0
                self.transform = self.isHighlighted ? CGAffineTransform(scaleX: 0.97, y: 0.97) : .identity
            }
        }
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if traitCollection.hasDifferentColorAppearance(comparedTo: previousTraitCollection) {
            layer.borderColor = UIColor.systemGray4.withAlphaComponent(0.15).cgColor
            layer.shadowColor = UIColor.black.cgColor
        }
    }
}
