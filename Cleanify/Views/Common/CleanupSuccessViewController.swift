//
//  CleanupSuccessViewController.swift
//  Cleanify
//

import UIKit
import Photos

enum CleanupResultKind: String {
    case photos
    case videos
    case swipe
    case compress
    case contacts
}

enum CleanupNextDestination: String {
    case photos
    case videos
    case compress
    case swipe
    case contacts
}

final class CleanupSuccessViewController: UIViewController {

    private let kind: CleanupResultKind
    private let itemCount: Int
    private let freedBytes: Int64
    private let originalBytes: Int64
    private let compressedBytes: Int64
    private let onNextDestination: ((CleanupNextDestination) -> Void)?
    private let onDone: (() -> Void)?

    private let scrollView = UIScrollView()
    private let contentView = UIView()

    private let badgeContainer = UIView()
    private let checkCircleOuter = UIView()
    private let checkCircleInner = UIView()
    private let checkIconView = UIImageView()

    private let statusPillLabel = UILabel()
    private let titleLabel = UILabel()
    private let highlightPill = UIView()
    private let highlightLabel = UILabel()
    private let subtitleLabel = UILabel()

    private let nativeAdContainer = UIView()
    private var nativeAdHeightConstraint: NSLayoutConstraint!
    private var nativeAdHelper: SubNativeAdHelper?

    private let nextSectionLabel = UILabel()
    private let nextCardButton = UIControl()
    private let nextIconBox = UIView()
    private let nextIconView = UIImageView()
    private let nextTextStack = UIStackView()
    private let nextTitleLabel = UILabel()
    private let nextSubtitleLabel = UILabel()
    private let nextChevronBadge = UIView()
    private let nextChevronView = UIImageView()

    private let doneButton = UIButton(type: .system)
    private lazy var nextDestination: CleanupNextDestination = pickRecommendedDestination()

    private let accentGreen = UIColor(red: 34/255, green: 197/255, blue: 94/255, alpha: 1.0)
    private let accentBlue = UIColor(red: 37/255, green: 99/255, blue: 235/255, alpha: 1.0)

    init(
        kind: CleanupResultKind,
        itemCount: Int,
        freedBytes: Int64 = 0,
        originalBytes: Int64 = 0,
        compressedBytes: Int64 = 0,
        onNextDestination: ((CleanupNextDestination) -> Void)? = nil,
        onDone: (() -> Void)? = nil
    ) {
        self.kind = kind
        self.itemCount = itemCount
        self.freedBytes = max(0, freedBytes)
        self.originalBytes = max(0, originalBytes)
        self.compressedBytes = max(0, compressedBytes)
        self.onNextDestination = onNextDestination
        self.onDone = onDone
        super.init(nibName: nil, bundle: nil)
        self.modalPresentationStyle = .fullScreen
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        if let isDark = UserDefaults.standard.object(forKey: "isDarkModeForced") as? Bool {
            overrideUserInterfaceStyle = isDark ? .dark : .light
        }
        setupUI()
        configureContent()
        setupConstraints()
        setupNativeAd()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        animateCelebration()
        AnalyticsManager.shared.logEvent("cleanup_success_viewed", parameters: [
            "kind": kind.rawValue,
            "items": itemCount,
            "freed_bytes": freedBytes
        ])
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if isBeingDismissed {
            nativeAdHelper?.collapse()
        }
    }

    // MARK: - Native Ad

    private func setupNativeAd() {
        let isSmallHeight = UIScreen.main.bounds.height < 720
        let helper = SubNativeAdHelper(
            containerView: nativeAdContainer,
            viewController: self,
            heightConstraint: nativeAdHeightConstraint,
            toggleKey: "sub_native_show",
            placementIdKey: "sub_native_id",
            analyticsPlacement: "cleanup_success_\(kind.rawValue)",
            requestKey: "cleanup_success_native_\(kind.rawValue)",
            defaultCardHeight: isSmallHeight ? 96 : 180,
            compactMode: isSmallHeight
        )
        helper.onAdLoaded = { [weak self] _ in
            UIView.animate(withDuration: 0.25) {
                self?.view.layoutIfNeeded()
            }
        }
        self.nativeAdHelper = helper
        helper.fetchRemoteConfigAndLoadNativeAd(allowPreloaded: true)
    }

    // MARK: - Recommendation Engine

    private func pickRecommendedDestination() -> CleanupNextDestination {
        let compressCandidates = VideoScanManager.shared.allVideos.filter {
            let size = VideoScanManager.shared.videoSizes[$0.localIdentifier] ?? 0
            return size >= 50 * 1024 * 1024 && !VideoCompressionManager.shared.isCompressed(assetId: $0.localIdentifier)
        }.count

        let dupPhotosCount = PhotoScanManager.shared.duplicateGroups.count + PhotoScanManager.shared.similarGroups.count
        let largeVideosCount = VideoScanManager.shared.largeVideos.count
        let contactsDupCount = ContactScanManager.shared.duplicateNameGroups.count + ContactScanManager.shared.duplicatePhoneGroups.count

        switch kind {
        case .photos, .swipe:
            if compressCandidates > 0 || largeVideosCount > 0 { return .compress }
            if contactsDupCount > 0 { return .contacts }
            return kind == .photos ? .swipe : .videos
        case .videos:
            if compressCandidates > 0 || largeVideosCount > 0 { return .compress }
            if dupPhotosCount > 0 { return .photos }
            return .swipe
        case .compress:
            if dupPhotosCount > 0 { return .photos }
            if largeVideosCount > 0 { return .videos }
            return .swipe
        case .contacts:
            if dupPhotosCount > 0 { return .photos }
            if compressCandidates > 0 || largeVideosCount > 0 { return .compress }
            return .swipe
        }
    }

    // MARK: - UI Setup

    private func setupUI() {
        view.backgroundColor = .systemGroupedBackground

        scrollView.showsVerticalScrollIndicator = false
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)

        contentView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(contentView)

        badgeContainer.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(badgeContainer)

        checkCircleOuter.backgroundColor = accentGreen.withAlphaComponent(0.14)
        checkCircleOuter.layer.cornerRadius = 46
        checkCircleOuter.translatesAutoresizingMaskIntoConstraints = false
        badgeContainer.addSubview(checkCircleOuter)

        checkCircleInner.backgroundColor = accentGreen
        checkCircleInner.layer.cornerRadius = 34
        checkCircleInner.layer.shadowColor = accentGreen.cgColor
        checkCircleInner.layer.shadowOpacity = 0.35
        checkCircleInner.layer.shadowRadius = 14
        checkCircleInner.layer.shadowOffset = CGSize(width: 0, height: 6)
        checkCircleInner.translatesAutoresizingMaskIntoConstraints = false
        checkCircleOuter.addSubview(checkCircleInner)

        let iconCfg = UIImage.SymbolConfiguration(pointSize: 30, weight: .bold)
        checkIconView.image = UIImage(systemName: "checkmark", withConfiguration: iconCfg)
        checkIconView.tintColor = .white
        checkIconView.contentMode = .scaleAspectFit
        checkIconView.translatesAutoresizingMaskIntoConstraints = false
        checkCircleInner.addSubview(checkIconView)

        statusPillLabel.text = L("cleanup.badge_done")
        statusPillLabel.font = .systemFont(ofSize: 11, weight: .heavy)
        statusPillLabel.textColor = accentGreen
        statusPillLabel.textAlignment = .center
        statusPillLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(statusPillLabel)

        titleLabel.font = UIFont.roundedFont(ofSize: 28, weight: .bold)
        titleLabel.textColor = .label
        titleLabel.textAlignment = .center
        titleLabel.numberOfLines = 0
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(titleLabel)

        highlightPill.backgroundColor = accentGreen.withAlphaComponent(0.14)
        highlightPill.layer.cornerRadius = 16
        highlightPill.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(highlightPill)

        highlightLabel.font = UIFont.roundedFont(ofSize: 17, weight: .heavy)
        highlightLabel.textColor = accentGreen
        highlightLabel.textAlignment = .center
        highlightLabel.translatesAutoresizingMaskIntoConstraints = false
        highlightPill.addSubview(highlightLabel)

        subtitleLabel.font = UIFont.roundedFont(ofSize: 15, weight: .medium)
        subtitleLabel.textColor = .secondaryLabel
        subtitleLabel.textAlignment = .center
        subtitleLabel.numberOfLines = 0
        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(subtitleLabel)

        nativeAdContainer.backgroundColor = .secondarySystemGroupedBackground
        nativeAdContainer.layer.cornerRadius = 16
        nativeAdContainer.layer.cornerCurve = .continuous
        nativeAdContainer.clipsToBounds = true
        nativeAdContainer.isHidden = true
        nativeAdContainer.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(nativeAdContainer)

        nextSectionLabel.text = L("cleanup.next_label")
        nextSectionLabel.font = .systemFont(ofSize: 11, weight: .bold)
        nextSectionLabel.textColor = .secondaryLabel
        nextSectionLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(nextSectionLabel)

        nextCardButton.backgroundColor = .secondarySystemGroupedBackground
        nextCardButton.layer.cornerRadius = 18
        nextCardButton.layer.cornerCurve = .continuous
        nextCardButton.layer.borderWidth = 1.0
        nextCardButton.layer.borderColor = UIColor.systemGray4.withAlphaComponent(0.18).cgColor
        nextCardButton.layer.shadowColor = UIColor.black.cgColor
        nextCardButton.layer.shadowOpacity = 0.05
        nextCardButton.layer.shadowRadius = 8
        nextCardButton.layer.shadowOffset = CGSize(width: 0, height: 4)
        nextCardButton.addTarget(self, action: #selector(didTapNextRecommendation), for: .touchUpInside)
        nextCardButton.addTarget(self, action: #selector(didHighlightNextCard), for: [.touchDown, .touchDragEnter])
        nextCardButton.addTarget(self, action: #selector(didUnhighlightNextCard), for: [.touchUpInside, .touchDragExit, .touchCancel])
        nextCardButton.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(nextCardButton)

        nextIconBox.layer.cornerRadius = 13
        nextIconBox.layer.cornerCurve = .continuous
        nextIconBox.isUserInteractionEnabled = false
        nextIconBox.translatesAutoresizingMaskIntoConstraints = false
        nextCardButton.addSubview(nextIconBox)

        nextIconView.contentMode = .scaleAspectFit
        nextIconView.isUserInteractionEnabled = false
        nextIconView.translatesAutoresizingMaskIntoConstraints = false
        nextIconBox.addSubview(nextIconView)

        nextTextStack.axis = .vertical
        nextTextStack.spacing = 3
        nextTextStack.alignment = .leading
        nextTextStack.isUserInteractionEnabled = false
        nextTextStack.translatesAutoresizingMaskIntoConstraints = false
        nextCardButton.addSubview(nextTextStack)

        nextTitleLabel.font = UIFont.roundedFont(ofSize: 16, weight: .bold)
        nextTitleLabel.textColor = .label
        nextTitleLabel.numberOfLines = 1
        nextTitleLabel.adjustsFontSizeToFitWidth = true
        nextTitleLabel.minimumScaleFactor = 0.85
        nextTextStack.addArrangedSubview(nextTitleLabel)

        nextSubtitleLabel.font = UIFont.roundedFont(ofSize: 13, weight: .medium)
        nextSubtitleLabel.textColor = .secondaryLabel
        nextSubtitleLabel.numberOfLines = 2
        nextTextStack.addArrangedSubview(nextSubtitleLabel)

        nextChevronBadge.layer.cornerRadius = 14
        nextChevronBadge.isUserInteractionEnabled = false
        nextChevronBadge.translatesAutoresizingMaskIntoConstraints = false
        nextCardButton.addSubview(nextChevronBadge)

        let chevronCfg = UIImage.SymbolConfiguration(pointSize: 12, weight: .bold)
        nextChevronView.image = UIImage(systemName: "chevron.right", withConfiguration: chevronCfg)?.withRenderingMode(.alwaysTemplate)
        nextChevronView.contentMode = .scaleAspectFit
        nextChevronView.isUserInteractionEnabled = false
        nextChevronView.translatesAutoresizingMaskIntoConstraints = false
        nextChevronBadge.addSubview(nextChevronView)

        doneButton.setTitle(L("cleanup.done_btn"), for: .normal)
        doneButton.setTitleColor(.white, for: .normal)
        doneButton.titleLabel?.font = UIFont.roundedFont(ofSize: 17, weight: .bold)
        doneButton.backgroundColor = accentBlue
        doneButton.layer.cornerRadius = 26
        doneButton.layer.shadowColor = accentBlue.cgColor
        doneButton.layer.shadowOpacity = 0.28
        doneButton.layer.shadowRadius = 10
        doneButton.layer.shadowOffset = CGSize(width: 0, height: 4)
        doneButton.addTarget(self, action: #selector(didTapDone), for: .touchUpInside)
        doneButton.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(doneButton)
    }

    private func configureContent() {
        let deviceName = LocalizationManager.shared.localizedDeviceName()
        let sizeText = formatBytes(freedBytes)

        switch kind {
        case .photos:
            titleLabel.text = L("cleanup.title_photos")
        case .videos:
            titleLabel.text = L("cleanup.title_videos")
        case .swipe:
            titleLabel.text = L("cleanup.title_swipe")
        case .compress:
            titleLabel.text = L("cleanup.title_compress")
        case .contacts:
            titleLabel.text = L("cleanup.title_contacts")
        }

        if kind == .compress && originalBytes > 0 && compressedBytes > 0 {
            let origStr = formatBytes(originalBytes)
            let compStr = formatBytes(compressedBytes)
            let savedStr = formatBytes(max(0, originalBytes - compressedBytes))
            highlightLabel.text = LF("cleanup.freed_value", savedStr)
            subtitleLabel.text = LF("cleanup.sub_compress", origStr, compStr, savedStr)
        } else if freedBytes > 0 {
            highlightLabel.text = LF("cleanup.freed_value", sizeText)
            subtitleLabel.text = LF("cleanup.sub_items_freed", itemCount, sizeText)
        } else if kind == .contacts {
            highlightLabel.text = LF("cleanup.items_cleaned", max(1, itemCount))
            subtitleLabel.text = L("cleanup.sub_contacts")
        } else {
            highlightLabel.text = LF("cleanup.items_cleaned", itemCount)
            subtitleLabel.text = LF("cleanup.sub_items_count", itemCount, deviceName)
        }

        let iconCfg = UIImage.SymbolConfiguration(pointSize: 20, weight: .semibold)
        let tintAccent: UIColor

        switch nextDestination {
        case .videos:
            nextTitleLabel.text = L("cleanup.next_videos")
            nextSubtitleLabel.text = L("cleanup.next_videos_sub")
            tintAccent = .systemOrange
            nextIconView.image = UIImage(systemName: "video.fill", withConfiguration: iconCfg)?.withRenderingMode(.alwaysTemplate)
        case .compress:
            nextTitleLabel.text = L("cleanup.next_compress")
            nextSubtitleLabel.text = L("cleanup.next_compress_sub")
            tintAccent = accentBlue
            let compressImg = UIImage(systemName: "arrow.down.right.and.arrow.up.left.rectangle.fill", withConfiguration: iconCfg)
                ?? UIImage(systemName: "rectangle.compress.vertical", withConfiguration: iconCfg)
            nextIconView.image = compressImg?.withRenderingMode(.alwaysTemplate)
        case .photos:
            nextTitleLabel.text = L("cleanup.next_photos")
            nextSubtitleLabel.text = L("cleanup.next_photos_sub")
            tintAccent = .systemPurple
            let photosImg = UIImage(systemName: "photo.stack.fill", withConfiguration: iconCfg)
                ?? UIImage(systemName: "photo.on.rectangle.angled", withConfiguration: iconCfg)
            nextIconView.image = photosImg?.withRenderingMode(.alwaysTemplate)
        case .swipe:
            nextTitleLabel.text = L("cleanup.next_swipe")
            nextSubtitleLabel.text = L("cleanup.next_swipe_sub")
            tintAccent = .systemPink
            nextIconView.image = UIImage(systemName: "hand.draw.fill", withConfiguration: iconCfg)?.withRenderingMode(.alwaysTemplate)
        case .contacts:
            nextTitleLabel.text = L("cleanup.next_contacts")
            nextSubtitleLabel.text = L("cleanup.next_contacts_sub")
            tintAccent = .systemTeal
            nextIconView.image = UIImage(systemName: "person.2.fill", withConfiguration: iconCfg)?.withRenderingMode(.alwaysTemplate)
        }

        nextIconView.tintColor = tintAccent
        nextIconBox.backgroundColor = tintAccent.withAlphaComponent(0.14)
        nextChevronView.tintColor = tintAccent
        nextChevronBadge.backgroundColor = tintAccent.withAlphaComponent(0.12)
    }

    private func setupConstraints() {
        nativeAdHeightConstraint = nativeAdContainer.heightAnchor.constraint(equalToConstant: 0)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),

            contentView.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            contentView.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            contentView.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            contentView.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            contentView.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),

            badgeContainer.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 22),
            badgeContainer.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
            badgeContainer.widthAnchor.constraint(equalToConstant: 92),
            badgeContainer.heightAnchor.constraint(equalToConstant: 92),

            checkCircleOuter.topAnchor.constraint(equalTo: badgeContainer.topAnchor),
            checkCircleOuter.leadingAnchor.constraint(equalTo: badgeContainer.leadingAnchor),
            checkCircleOuter.trailingAnchor.constraint(equalTo: badgeContainer.trailingAnchor),
            checkCircleOuter.bottomAnchor.constraint(equalTo: badgeContainer.bottomAnchor),

            checkCircleInner.centerXAnchor.constraint(equalTo: checkCircleOuter.centerXAnchor),
            checkCircleInner.centerYAnchor.constraint(equalTo: checkCircleOuter.centerYAnchor),
            checkCircleInner.widthAnchor.constraint(equalToConstant: 68),
            checkCircleInner.heightAnchor.constraint(equalToConstant: 68),

            checkIconView.centerXAnchor.constraint(equalTo: checkCircleInner.centerXAnchor),
            checkIconView.centerYAnchor.constraint(equalTo: checkCircleInner.centerYAnchor),

            statusPillLabel.topAnchor.constraint(equalTo: badgeContainer.bottomAnchor, constant: 14),
            statusPillLabel.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),

            titleLabel.topAnchor.constraint(equalTo: statusPillLabel.bottomAnchor, constant: 4),
            titleLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 24),
            titleLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -24),

            highlightPill.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 12),
            highlightPill.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),

            highlightLabel.topAnchor.constraint(equalTo: highlightPill.topAnchor, constant: 7),
            highlightLabel.bottomAnchor.constraint(equalTo: highlightPill.bottomAnchor, constant: -7),
            highlightLabel.leadingAnchor.constraint(equalTo: highlightPill.leadingAnchor, constant: 16),
            highlightLabel.trailingAnchor.constraint(equalTo: highlightPill.trailingAnchor, constant: -16),

            subtitleLabel.topAnchor.constraint(equalTo: highlightPill.bottomAnchor, constant: 10),
            subtitleLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 28),
            subtitleLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -28),

            nativeAdContainer.topAnchor.constraint(equalTo: subtitleLabel.bottomAnchor, constant: 18),
            nativeAdContainer.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            nativeAdContainer.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            nativeAdHeightConstraint,

            nextSectionLabel.topAnchor.constraint(equalTo: nativeAdContainer.bottomAnchor, constant: 18),
            nextSectionLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 20),
            nextSectionLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -20),

            nextCardButton.topAnchor.constraint(equalTo: nextSectionLabel.bottomAnchor, constant: 8),
            nextCardButton.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            nextCardButton.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            nextCardButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 76),

            nextIconBox.leadingAnchor.constraint(equalTo: nextCardButton.leadingAnchor, constant: 14),
            nextIconBox.centerYAnchor.constraint(equalTo: nextCardButton.centerYAnchor),
            nextIconBox.widthAnchor.constraint(equalToConstant: 48),
            nextIconBox.heightAnchor.constraint(equalToConstant: 48),

            nextIconView.centerXAnchor.constraint(equalTo: nextIconBox.centerXAnchor),
            nextIconView.centerYAnchor.constraint(equalTo: nextIconBox.centerYAnchor),
            nextIconView.widthAnchor.constraint(lessThanOrEqualToConstant: 26),
            nextIconView.heightAnchor.constraint(lessThanOrEqualToConstant: 26),

            nextTextStack.leadingAnchor.constraint(equalTo: nextIconBox.trailingAnchor, constant: 12),
            nextTextStack.trailingAnchor.constraint(equalTo: nextChevronBadge.leadingAnchor, constant: -12),
            nextTextStack.centerYAnchor.constraint(equalTo: nextCardButton.centerYAnchor),
            nextTextStack.topAnchor.constraint(greaterThanOrEqualTo: nextCardButton.topAnchor, constant: 14),
            nextTextStack.bottomAnchor.constraint(lessThanOrEqualTo: nextCardButton.bottomAnchor, constant: -14),

            nextChevronBadge.trailingAnchor.constraint(equalTo: nextCardButton.trailingAnchor, constant: -14),
            nextChevronBadge.centerYAnchor.constraint(equalTo: nextCardButton.centerYAnchor),
            nextChevronBadge.widthAnchor.constraint(equalToConstant: 28),
            nextChevronBadge.heightAnchor.constraint(equalToConstant: 28),

            nextChevronView.centerXAnchor.constraint(equalTo: nextChevronBadge.centerXAnchor),
            nextChevronView.centerYAnchor.constraint(equalTo: nextChevronBadge.centerYAnchor),
            nextChevronView.widthAnchor.constraint(equalToConstant: 12),
            nextChevronView.heightAnchor.constraint(equalToConstant: 14),

            doneButton.topAnchor.constraint(equalTo: nextCardButton.bottomAnchor, constant: 20),
            doneButton.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 20),
            doneButton.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -20),
            doneButton.heightAnchor.constraint(equalToConstant: 52),
            doneButton.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -20)
        ])
    }

    private func animateCelebration() {
        badgeContainer.transform = CGAffineTransform(scaleX: 0.72, y: 0.72)
        UIView.animate(
            withDuration: 0.55,
            delay: 0,
            usingSpringWithDamping: 0.65,
            initialSpringVelocity: 0.7,
            options: .curveEaseOut,
            animations: {
                self.badgeContainer.transform = .identity
            }
        )
    }

    // MARK: - Actions

    @objc private func didHighlightNextCard() {
        UIView.animate(withDuration: 0.1) {
            self.nextCardButton.alpha = 0.78
            self.nextCardButton.transform = CGAffineTransform(scaleX: 0.98, y: 0.98)
        }
    }

    @objc private func didUnhighlightNextCard() {
        UIView.animate(withDuration: 0.12) {
            self.nextCardButton.alpha = 1.0
            self.nextCardButton.transform = .identity
        }
    }

    @objc private func didTapNextRecommendation() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        AnalyticsManager.shared.logEvent("cleanup_success_next_tapped", parameters: [
            "from": kind.rawValue,
            "destination": nextDestination.rawValue
        ])
        nativeAdHelper?.collapse()

        let presenter = presentingViewController ?? view.window?.rootViewController
        let destination = nextDestination
        let customHandler = onNextDestination

        dismiss(animated: true) {
            if let customHandler = customHandler {
                customHandler(destination)
            } else {
                Self.navigateDefault(from: presenter, to: destination)
            }
        }
    }

    @objc private func didTapDone() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        AnalyticsManager.shared.logEvent("cleanup_success_done_tapped", parameters: [
            "kind": kind.rawValue
        ])
        nativeAdHelper?.collapse()

        let presenter = presentingViewController
        let doneHandler = onDone

        dismiss(animated: true) {
            if let doneHandler = doneHandler {
                doneHandler()
            } else if let presenter = presenter {
                PhotosInterstitialManager.shared.showAdIfAvailable(
                    from: presenter,
                    toggleKey: "sub_inter_show",
                    placement: "cleanup_success_done",
                    cooldownSeconds: 20.0
                ) {}
            }
        }
    }

    private static func findTabBarController(from vc: UIViewController?) -> UITabBarController? {
        guard let vc = vc else { return nil }
        if let tab = vc as? UITabBarController { return tab }
        if let tab = vc.tabBarController { return tab }
        for child in vc.children {
            if let found = findTabBarController(from: child) {
                return found
            }
        }
        return nil
    }

    static func navigateDefault(from presenter: UIViewController?, to destination: CleanupNextDestination) {
        let activeRoot = presenter ?? UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first { $0.isKeyWindow }?
            .rootViewController

        let tabBar = findTabBarController(from: activeRoot)
        let currentNav = (tabBar?.selectedViewController as? UINavigationController)
            ?? (activeRoot as? UINavigationController)
            ?? activeRoot?.navigationController

        let photosNav = tabBar?.viewControllers?[safe: 1] as? UINavigationController
        let videosNav = tabBar?.viewControllers?[safe: 2] as? UINavigationController

        switch destination {
        case .photos:
            if let tabBar = tabBar, let photosNav = photosNav {
                let targetVC: UIViewController?
                if !PhotoScanManager.shared.duplicateGroups.isEmpty {
                    let gridVC = PhotoGridViewController(categoryType: .duplicates, categoryTitle: L("photos.cat_duplicates"))
                    gridVC.hidesBottomBarWhenPushed = true
                    targetVC = gridVC
                } else if !PhotoScanManager.shared.similarGroups.isEmpty {
                    let gridVC = PhotoGridViewController(categoryType: .similar, categoryTitle: L("photos.cat_similar"))
                    gridVC.hidesBottomBarWhenPushed = true
                    targetVC = gridVC
                } else {
                    targetVC = nil
                }
                route(tabBar: tabBar, targetIndex: 1, targetNav: photosNav, currentNav: currentNav, pushVC: targetVC)
            } else {
                currentNav?.popToRootViewController(animated: true)
            }

        case .videos:
            if let tabBar = tabBar, let videosNav = videosNav {
                let targetVC: UIViewController?
                if !VideoScanManager.shared.largeVideos.isEmpty {
                    let gridVC = VideoGridViewController(categoryType: .large, categoryTitle: L("videos.cat_large"))
                    gridVC.hidesBottomBarWhenPushed = true
                    targetVC = gridVC
                } else {
                    targetVC = nil
                }
                route(tabBar: tabBar, targetIndex: 2, targetNav: videosNav, currentNav: currentNav, pushVC: targetVC)
            } else {
                currentNav?.popToRootViewController(animated: true)
            }

        case .contacts:
            if let tabBar = tabBar,
               let contactsNav = tabBar.viewControllers?[safe: 3] as? UINavigationController {
                route(tabBar: tabBar, targetIndex: 3, targetNav: contactsNav, currentNav: currentNav, pushVC: nil)
            } else {
                currentNav?.popToRootViewController(animated: false)
                tabBar?.selectedIndex = 3
            }

        case .compress:
            let compressorVC = VideoCompressorListViewController()
            compressorVC.hidesBottomBarWhenPushed = true
            if let tabBar = tabBar, let videosNav = videosNav {
                route(tabBar: tabBar, targetIndex: 2, targetNav: videosNav, currentNav: currentNav, pushVC: compressorVC)
            } else if let nav = currentNav {
                nav.pushViewController(compressorVC, animated: true)
            }

        case .swipe:
            let swipeVC = SwipePhotosViewController()
            swipeVC.hidesBottomBarWhenPushed = true
            if let tabBar = tabBar, let photosNav = photosNav {
                route(tabBar: tabBar, targetIndex: 1, targetNav: photosNav, currentNav: currentNav, pushVC: swipeVC)
            } else if let nav = currentNav {
                nav.pushViewController(swipeVC, animated: true)
            }
        }
    }

    private static func route(
        tabBar: UITabBarController,
        targetIndex: Int,
        targetNav: UINavigationController,
        currentNav: UINavigationController?,
        pushVC: UIViewController?
    ) {
        if tabBar.selectedIndex != targetIndex {
            currentNav?.popToRootViewController(animated: false)
            targetNav.popToRootViewController(animated: false)
            tabBar.selectedIndex = targetIndex
            tabBar.delegate?.tabBarController?(tabBar, didSelect: targetNav)
            if let pushVC = pushVC {
                DispatchQueue.main.async {
                    targetNav.pushViewController(pushVC, animated: true)
                }
            }
        } else if let pushVC = pushVC {
            if let rootVC = targetNav.viewControllers.first {
                targetNav.setViewControllers([rootVC, pushVC], animated: true)
            } else {
                targetNav.pushViewController(pushVC, animated: true)
            }
        } else {
            targetNav.popToRootViewController(animated: true)
        }
    }

    private func formatBytes(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useGB, .useMB, .useKB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: bytes)
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        return indices.contains(index) ? self[index] : nil
    }
}
