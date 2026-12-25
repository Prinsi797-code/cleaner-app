//
//  LanguageSelectionViewController.swift
//  Cleanify
//

import UIKit
import FirebaseRemoteConfig
import GoogleMobileAds

final class LanguageSelectionViewController: UIViewController, NativeAdDelegate {

    private let isSettingsMode: Bool
    private let accentBlue = UIColor(red: 37/255, green: 99/255, blue: 235/255, alpha: 1.0)

    private var selectedLanguage: AppLanguage
    private var isProcessingDone = false

    // Header
    private let headerView = UIView()
    private let leadingBadgeView = UIView()
    private let globeImageView = UIImageView()
    private let closeButton = UIButton(type: .system)
    private let navTitleLabel = UILabel()
    private let doneButton = UIButton(type: .system)
    private let doneSpinner = UIActivityIndicatorView(style: .medium)

    // Scroll content
    private let scrollView = UIScrollView()
    private let contentView = UIView()
    private let heroCardView = UIView()
    private let heroTitleLabel = UILabel()
    private let heroSubtitleLabel = UILabel()
    private let sectionHeaderLabel = UILabel()
    private let languagesStack = UIStackView()
    private var languageRows: [AppLanguage: LanguageOptionRowView] = [:]

    // Superview Bottom Big Native Ad
    private let bottomAdContainer = UIView()
    private let bottomAdTopDivider = UIView()
    private var collapsedAdHeightConstraint: NSLayoutConstraint!
    private var scrollBottomToAdTopConstraint: NSLayoutConstraint!
    private var scrollBottomToViewBottomConstraint: NSLayoutConstraint!

    private var currentNativeAd: NativeAd?
    private var isRequestingNativeAd = false
    private var hasRecordedBottomImpression = false
    private var hasLeftScreen = false
    private var hasStartedInterstitialPreload = false

    init(isSettingsMode: Bool = false) {
        self.isSettingsMode = isSettingsMode
        self.selectedLanguage = LocalizationManager.shared.currentLanguage
        super.init(nibName: nil, bundle: nil)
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
        setupConstraints()
        applyLiveLanguageTexts()
        observeNotifications()
        prepareAdsIfNeeded()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        AnalyticsManager.shared.logEvent("language_screen_viewed", parameters: [
            "mode": isSettingsMode ? "settings" : "first_launch"
        ])
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if isBeingDismissed || isMovingFromParent {
            hasLeftScreen = true
            salvageUnusedNativeAdIfNeeded()
        }
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    // MARK: - Observers & Ad Loading

    private func observeNotifications() {
        NotificationCenter.default.addObserver(self, selector: #selector(handleAdsStateUpdated), name: AdManager.remoteConfigDidUpdateNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(handleAdsStateUpdated), name: .consentStatusChanged, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(handleAdsStateUpdated), name: AdManager.rescuedAdDidBecomeAvailableNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(handlePremiumChanged), name: .premiumStatusChanged, object: nil)
    }

    @objc private func handlePremiumChanged() {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            if PremiumManager.shared.isPremium {
                self.collapseBottomAd()
            }
        }
    }

    @objc private func handleAdsStateUpdated() {
        DispatchQueue.main.async { [weak self] in
            guard let self = self, !self.hasLeftScreen else { return }
            self.prepareAdsIfNeeded()
        }
    }

    private func prepareAdsIfNeeded() {
        guard !PremiumManager.shared.isPremium,
              GoogleMobileAdsConsentManager.shared.canRequestAds else {
            collapseBottomAd()
            return
        }

        guard AdManager.shared.hasFetchedRemoteConfig else {
            AdManager.shared.fetchRemoteConfig { [weak self] in
                DispatchQueue.main.async {
                    self?.prepareAdsIfNeeded()
                }
            }
            return
        }

        preloadLanguageInterstitialIfNeeded()
        loadBigNativeAdIfNeeded()
    }

    private func preloadLanguageInterstitialIfNeeded() {
        guard !hasStartedInterstitialPreload else { return }
        hasStartedInterstitialPreload = true
        AdManager.shared.preloadInterstitial(
            placementIdKey: "language_inter_id",
            toggleKey: "language_inter_show",
            fallbackPlacementIdKeys: ["sub_inter_id", "common_inter_id"],
            originScreen: "LanguageSelection"
        )
    }

    private func loadBigNativeAdIfNeeded() {
        guard currentNativeAd == nil, !isRequestingNativeAd, !hasLeftScreen else { return }

        let rc = RemoteConfig.remoteConfig()
        guard rc.configValue(forKey: "language_native_show").boolValue else {
            AdManager.shared.adFlowLog("⏭️ SKIP_REQUEST", "format=Native key='language_native_id' reason=toggle(language_native_show)=false")
            collapseBottomAd()
            return
        }

        isRequestingNativeAd = true
        AdManager.shared.requestOrReuseNativeAd(
            placementIdKey: "language_native_id",
            toggleKey: "language_native_show",
            fallbackPlacementIdKeys: ["sub_native_id", "main_preload_native_id"],
            requestKey: "language_bottom_native",
            forceFresh: false,
            owner: self,
            onReceive: { [weak self] nativeAd in
                guard let self = self else {
                    AdManager.shared.rescueNativeAd(nativeAd, placementIdKey: "language_native_id", originScreen: "LanguageDismissed")
                    return
                }
                self.isRequestingNativeAd = false
                if self.hasLeftScreen || PremiumManager.shared.isPremium {
                    AdManager.shared.rescueNativeAd(nativeAd, placementIdKey: "language_native_id", originScreen: "LanguageSelection")
                    return
                }
                self.renderBigNativeAd(nativeAd)
            },
            onFail: { [weak self] in
                guard let self = self else { return }
                self.isRequestingNativeAd = false
                self.collapseBottomAd()
            }
        )
    }

    private func renderBigNativeAd(_ nativeAd: NativeAd) {
        currentNativeAd = nativeAd
        hasRecordedBottomImpression = false

        let unitID = nativeAd.responseInfo.loadedAdNetworkResponseInfo?.adUnitMapping["adUnit"] as? String
            ?? AdManager.shared.resolveAdUnitID(primaryKey: "language_native_id", fallbackKeys: ["sub_native_id", "main_preload_native_id"])
        let adSource = nativeAd.responseInfo.loadedAdNetworkResponseInfo?.adSourceName

        nativeAd.delegate = self
        nativeAd.paidEventHandler = { [weak self] adValue in
            guard self != nil else { return }
            AdManager.shared.trackPaidAdValue(
                adValue,
                placementKey: unitID.isEmpty ? "language_native_id" : unitID,
                format: "native",
                adSource: adSource,
                screenName: "LanguageSelectionViewController"
            )
        }

        bottomAdContainer.subviews
            .filter { $0 !== bottomAdTopDivider }
            .forEach { $0.removeFromSuperview() }

        let cardView = NativeAdCardView()
        cardView.backgroundColor = .secondarySystemGroupedBackground
        cardView.layer.cornerRadius = 16
        cardView.layer.cornerCurve = .continuous
        cardView.layer.borderWidth = 0.5
        cardView.layer.borderColor = UIColor.separator.withAlphaComponent(0.35).cgColor
        cardView.translatesAutoresizingMaskIntoConstraints = false
        bottomAdContainer.addSubview(cardView)

        let isCompactHeight = view.bounds.height > 0 && view.bounds.height < 720
        let mediaHeight: CGFloat = isCompactHeight ? 96 : 108
        let cardHeight: CGFloat = isCompactHeight ? 166 : 180

        NSLayoutConstraint.activate([
            cardView.topAnchor.constraint(equalTo: bottomAdContainer.topAnchor, constant: 8),
            cardView.leadingAnchor.constraint(equalTo: bottomAdContainer.leadingAnchor, constant: 12),
            cardView.trailingAnchor.constraint(equalTo: bottomAdContainer.trailingAnchor, constant: -12),
            cardView.heightAnchor.constraint(equalToConstant: cardHeight),
            cardView.bottomAnchor.constraint(equalTo: bottomAdContainer.safeAreaLayoutGuide.bottomAnchor, constant: -4)
        ])

        cardView.populate(with: nativeAd, compactMode: false, mediaHeight: mediaHeight)

        collapsedAdHeightConstraint.isActive = false
        scrollBottomToViewBottomConstraint.isActive = false
        scrollBottomToAdTopConstraint.isActive = true
        bottomAdContainer.isHidden = false

        UIView.animate(withDuration: 0.25) {
            self.view.layoutIfNeeded()
        }

        if AdManager.shared.markNativeDisplayIfFirstTime(nativeAd, on: self) {
            AdManager.shared.logScreenDisplay(format: "NativeBig", key: "language_native_id", on: self)
        }
    }

    private func collapseBottomAd() {
        currentNativeAd = nil
        bottomAdContainer.subviews
            .filter { $0 !== bottomAdTopDivider }
            .forEach { $0.removeFromSuperview() }
        bottomAdContainer.isHidden = true
        scrollBottomToAdTopConstraint.isActive = false
        scrollBottomToViewBottomConstraint.isActive = true
        collapsedAdHeightConstraint.isActive = true
        view.layoutIfNeeded()
    }

    private func salvageUnusedNativeAdIfNeeded() {
        guard let ad = currentNativeAd, !hasRecordedBottomImpression, !PremiumManager.shared.isPremium else {
            return
        }
        currentNativeAd = nil
        AdManager.shared.rescueNativeAd(ad, placementIdKey: "language_native_id", originScreen: "LanguageSelectionViewController")
    }

    func nativeAdDidRecordImpression(_ nativeAd: NativeAd) {
        hasRecordedBottomImpression = true
        AnalyticsManager.shared.logNativeAdImpression(placement: "language_bottom_native")
    }

    // MARK: - UI Setup

    private func setupUI() {
        view.backgroundColor = .systemGroupedBackground

        // Header Bar
        headerView.backgroundColor = .clear
        headerView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(headerView)

        if isSettingsMode {
            let xmarkCfg = UIImage.SymbolConfiguration(pointSize: 14, weight: .bold)
            closeButton.setImage(UIImage(systemName: "xmark", withConfiguration: xmarkCfg), for: .normal)
            closeButton.tintColor = .label
            closeButton.backgroundColor = .secondarySystemGroupedBackground
            closeButton.layer.cornerRadius = 19
            closeButton.translatesAutoresizingMaskIntoConstraints = false
            closeButton.addTarget(self, action: #selector(didTapClose), for: .touchUpInside)
            headerView.addSubview(closeButton)
        } else {
            leadingBadgeView.backgroundColor = accentBlue.withAlphaComponent(0.12)
            leadingBadgeView.layer.cornerRadius = 19
            leadingBadgeView.translatesAutoresizingMaskIntoConstraints = false
            headerView.addSubview(leadingBadgeView)

            let globeCfg = UIImage.SymbolConfiguration(pointSize: 18, weight: .semibold)
            globeImageView.image = UIImage(systemName: "globe", withConfiguration: globeCfg)
            globeImageView.tintColor = accentBlue
            globeImageView.contentMode = .scaleAspectFit
            globeImageView.translatesAutoresizingMaskIntoConstraints = false
            leadingBadgeView.addSubview(globeImageView)
        }

        navTitleLabel.textColor = .label
        navTitleLabel.adjustsFontSizeToFitWidth = true
        navTitleLabel.minimumScaleFactor = 0.75
        navTitleLabel.translatesAutoresizingMaskIntoConstraints = false
        headerView.addSubview(navTitleLabel)

        doneButton.backgroundColor = accentBlue
        doneButton.setTitleColor(.white, for: .normal)
        doneButton.tintColor = .white
        doneButton.layer.cornerRadius = 18
        doneButton.contentEdgeInsets = UIEdgeInsets(top: 8, left: 16, bottom: 8, right: 14)
        doneButton.semanticContentAttribute = .forceRightToLeft
        doneButton.layer.shadowColor = accentBlue.cgColor
        doneButton.layer.shadowOpacity = 0.25
        doneButton.layer.shadowRadius = 8
        doneButton.layer.shadowOffset = CGSize(width: 0, height: 3)
        doneButton.translatesAutoresizingMaskIntoConstraints = false
        doneButton.addTarget(self, action: #selector(didTapDone), for: .touchUpInside)
        headerView.addSubview(doneButton)

        doneSpinner.color = .white
        doneSpinner.hidesWhenStopped = true
        doneSpinner.translatesAutoresizingMaskIntoConstraints = false
        doneButton.addSubview(doneSpinner)

        // ScrollView
        scrollView.showsVerticalScrollIndicator = false
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)

        contentView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(contentView)

        // Hero Card
        heroCardView.backgroundColor = .secondarySystemGroupedBackground
        heroCardView.layer.cornerRadius = 20
        heroCardView.layer.cornerCurve = .continuous
        heroCardView.layer.shadowColor = UIColor.black.cgColor
        heroCardView.layer.shadowOpacity = 0.05
        heroCardView.layer.shadowOffset = CGSize(width: 0, height: 4)
        heroCardView.layer.shadowRadius = 10
        heroCardView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(heroCardView)

        heroTitleLabel.textColor = .label
        heroTitleLabel.numberOfLines = 0
        heroTitleLabel.translatesAutoresizingMaskIntoConstraints = false
        heroCardView.addSubview(heroTitleLabel)

        heroSubtitleLabel.textColor = .secondaryLabel
        heroSubtitleLabel.numberOfLines = 0
        heroSubtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        heroCardView.addSubview(heroSubtitleLabel)

        // Section Label
        sectionHeaderLabel.textColor = .secondaryLabel
        sectionHeaderLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(sectionHeaderLabel)

        // Languages Stack
        languagesStack.axis = .vertical
        languagesStack.spacing = 10
        languagesStack.alignment = .fill
        languagesStack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(languagesStack)

        for language in AppLanguage.allCases {
            let row = LanguageOptionRowView(language: language, accentColor: accentBlue)
            row.addTarget(self, action: #selector(didTapLanguageRow(_:)), for: .touchUpInside)
            languagesStack.addArrangedSubview(row)
            languageRows[language] = row
        }

        // Bottom Native Ad Container (pinned to superview bottom)
        bottomAdContainer.backgroundColor = .systemGroupedBackground
        bottomAdContainer.isHidden = true
        bottomAdContainer.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(bottomAdContainer)

        bottomAdTopDivider.backgroundColor = UIColor.separator.withAlphaComponent(0.35)
        bottomAdTopDivider.translatesAutoresizingMaskIntoConstraints = false
        bottomAdContainer.addSubview(bottomAdTopDivider)
    }

    private func setupConstraints() {
        let leadingAnchorView: UIView = isSettingsMode ? closeButton : leadingBadgeView

        collapsedAdHeightConstraint = bottomAdContainer.heightAnchor.constraint(equalToConstant: 0)
        collapsedAdHeightConstraint.isActive = true

        scrollBottomToViewBottomConstraint = scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        scrollBottomToAdTopConstraint = scrollView.bottomAnchor.constraint(equalTo: bottomAdContainer.topAnchor)
        scrollBottomToViewBottomConstraint.isActive = true

        NSLayoutConstraint.activate([
            headerView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            headerView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            headerView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            headerView.heightAnchor.constraint(equalToConstant: 48),

            leadingAnchorView.leadingAnchor.constraint(equalTo: headerView.leadingAnchor),
            leadingAnchorView.centerYAnchor.constraint(equalTo: headerView.centerYAnchor),
            leadingAnchorView.widthAnchor.constraint(equalToConstant: 38),
            leadingAnchorView.heightAnchor.constraint(equalToConstant: 38),

            navTitleLabel.leadingAnchor.constraint(equalTo: leadingAnchorView.trailingAnchor, constant: 12),
            navTitleLabel.centerYAnchor.constraint(equalTo: headerView.centerYAnchor),
            navTitleLabel.trailingAnchor.constraint(lessThanOrEqualTo: doneButton.leadingAnchor, constant: -10),

            doneButton.trailingAnchor.constraint(equalTo: headerView.trailingAnchor),
            doneButton.centerYAnchor.constraint(equalTo: headerView.centerYAnchor),
            doneButton.heightAnchor.constraint(equalToConstant: 36),

            doneSpinner.centerXAnchor.constraint(equalTo: doneButton.centerXAnchor),
            doneSpinner.centerYAnchor.constraint(equalTo: doneButton.centerYAnchor),

            scrollView.topAnchor.constraint(equalTo: headerView.bottomAnchor, constant: 8),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),

            contentView.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            contentView.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            contentView.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            contentView.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            contentView.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),

            heroCardView.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 8),
            heroCardView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 20),
            heroCardView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -20),

            heroTitleLabel.topAnchor.constraint(equalTo: heroCardView.topAnchor, constant: 16),
            heroTitleLabel.leadingAnchor.constraint(equalTo: heroCardView.leadingAnchor, constant: 18),
            heroTitleLabel.trailingAnchor.constraint(equalTo: heroCardView.trailingAnchor, constant: -18),

            heroSubtitleLabel.topAnchor.constraint(equalTo: heroTitleLabel.bottomAnchor, constant: 6),
            heroSubtitleLabel.leadingAnchor.constraint(equalTo: heroCardView.leadingAnchor, constant: 18),
            heroSubtitleLabel.trailingAnchor.constraint(equalTo: heroCardView.trailingAnchor, constant: -18),
            heroSubtitleLabel.bottomAnchor.constraint(equalTo: heroCardView.bottomAnchor, constant: -16),

            sectionHeaderLabel.topAnchor.constraint(equalTo: heroCardView.bottomAnchor, constant: 18),
            sectionHeaderLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 24),
            sectionHeaderLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -24),

            languagesStack.topAnchor.constraint(equalTo: sectionHeaderLabel.bottomAnchor, constant: 10),
            languagesStack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 20),
            languagesStack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -20),
            languagesStack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -24),

            bottomAdContainer.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            bottomAdContainer.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            bottomAdContainer.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            bottomAdTopDivider.topAnchor.constraint(equalTo: bottomAdContainer.topAnchor),
            bottomAdTopDivider.leadingAnchor.constraint(equalTo: bottomAdContainer.leadingAnchor),
            bottomAdTopDivider.trailingAnchor.constraint(equalTo: bottomAdContainer.trailingAnchor),
            bottomAdTopDivider.heightAnchor.constraint(equalToConstant: 0.75)
        ])

        if !isSettingsMode {
            NSLayoutConstraint.activate([
                globeImageView.centerXAnchor.constraint(equalTo: leadingBadgeView.centerXAnchor),
                globeImageView.centerYAnchor.constraint(equalTo: leadingBadgeView.centerYAnchor)
            ])
        }
    }

    private func applyLiveLanguageTexts() {
        let loc = LocalizationManager.shared
        let lang = selectedLanguage

        navTitleLabel.text = loc.text("lang.nav_title", language: lang)
        navTitleLabel.font = loc.uiFont(size: 20, weight: .bold, rounded: true, language: lang)

        heroTitleLabel.text = loc.text("lang.title", language: lang)
        heroTitleLabel.font = loc.uiFont(size: 24, weight: .bold, rounded: true, language: lang)

        heroSubtitleLabel.text = loc.text("lang.subtitle", language: lang)
        heroSubtitleLabel.font = loc.uiFont(size: 14, weight: .medium, rounded: true, language: lang)

        sectionHeaderLabel.text = loc.text("lang.section_available", language: lang).uppercased()
        sectionHeaderLabel.font = loc.uiFont(size: 12, weight: .bold, rounded: false, language: lang)

        updateDoneButtonTitle()

        let badgeText = loc.text("lang.selected_badge", language: lang)
        for (rowLang, row) in languageRows {
            row.updateSelection(isSelected: rowLang == selectedLanguage, selectedBadgeText: badgeText, badgeLanguage: lang)
        }
    }

    private func updateDoneButtonTitle() {
        let loc = LocalizationManager.shared
        if isProcessingDone {
            doneButton.setTitle("   ", for: .normal)
            doneButton.setImage(nil, for: .normal)
            doneSpinner.startAnimating()
        } else {
            doneSpinner.stopAnimating()
            doneButton.setTitle("\(loc.text("lang.done", language: selectedLanguage)) ", for: .normal)
            let checkCfg = UIImage.SymbolConfiguration(pointSize: 12, weight: .bold)
            doneButton.setImage(UIImage(systemName: "checkmark", withConfiguration: checkCfg), for: .normal)
            doneButton.titleLabel?.font = loc.uiFont(size: 14, weight: .bold, rounded: true, language: selectedLanguage)
        }
    }

    // MARK: - Actions

    @objc private func didTapLanguageRow(_ sender: LanguageOptionRowView) {
        guard !isProcessingDone else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        selectedLanguage = sender.language
        applyLiveLanguageTexts()
    }

    @objc private func didTapClose() {
        guard !isProcessingDone else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        isProcessingDone = true
        doneButton.isEnabled = false
        closeButton.isEnabled = false

        hasLeftScreen = true
        salvageUnusedNativeAdIfNeeded()

        AdManager.shared.showActionInterstitial(
            placementIdKey: "language_inter_id",
            toggleKey: "language_inter_show",
            fallbackIDKeys: ["sub_inter_id", "common_inter_id"],
            respectCooldown: false,
            from: self,
            action: "settings_language_close"
        ) { [weak self] in
            self?.isProcessingDone = false
            self?.dismiss(animated: true)
        }
    }

    @objc private func didTapDone() {
        guard !isProcessingDone else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        isProcessingDone = true
        doneButton.isEnabled = false
        closeButton.isEnabled = false
        updateDoneButtonTitle()

        LocalizationManager.shared.setLanguage(selectedLanguage, markSelected: true)
        AnalyticsManager.shared.logEvent("language_selected", parameters: [
            "language_code": selectedLanguage.rawValue,
            "mode": isSettingsMode ? "settings" : "first_launch"
        ])

        hasLeftScreen = true
        salvageUnusedNativeAdIfNeeded()

        if !isSettingsMode && GoogleMobileAdsConsentManager.shared.canRequestAds {
            if AdManager.shared.hasFetchedRemoteConfig || AdManager.shared.isToggleEnabled("common_banner_show") {
                CommonBannerAdHelper.preloadNextBanner(from: self)
            }
        }

        let actionTag = isSettingsMode ? "settings_language_done" : "language_done"
        AdManager.shared.showActionInterstitial(
            placementIdKey: "language_inter_id",
            toggleKey: "language_inter_show",
            fallbackIDKeys: ["sub_inter_id", "common_inter_id"],
            respectCooldown: false,
            from: self,
            action: actionTag
        ) { [weak self] in
            guard let self = self else { return }
            self.isProcessingDone = false
            if self.isSettingsMode {
                self.dismiss(animated: true)
            } else {
                self.transitionToOnboarding()
            }
        }
    }

    private func transitionToOnboarding() {
        OnboardingTransitionHelper.pushRoot(from: self, to: Onboarding1VC())
    }
}

// MARK: - LanguageOptionRowView

private final class LanguageOptionRowView: UIControl {

    let language: AppLanguage
    private let accentColor: UIColor

    private let cardView = UIView()
    private let flagContainer = UIView()
    private let flagLabel = UILabel()
    private let nativeNameLabel = UILabel()
    private let englishNameLabel = UILabel()
    private let selectedBadgeLabel = UILabel()
    private let checkCircle = UIView()
    private let checkIcon = UIImageView()

    init(language: AppLanguage, accentColor: UIColor) {
        self.language = language
        self.accentColor = accentColor
        super.init(frame: .zero)
        setupUI()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupUI() {
        translatesAutoresizingMaskIntoConstraints = false

        cardView.backgroundColor = .secondarySystemGroupedBackground
        cardView.layer.cornerRadius = 16
        cardView.layer.cornerCurve = .continuous
        cardView.layer.borderWidth = 1.0
        cardView.layer.borderColor = UIColor.separator.withAlphaComponent(0.35).cgColor
        cardView.isUserInteractionEnabled = false
        cardView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(cardView)

        flagContainer.backgroundColor = .tertiarySystemGroupedBackground
        flagContainer.layer.cornerRadius = 21
        flagContainer.translatesAutoresizingMaskIntoConstraints = false
        cardView.addSubview(flagContainer)

        flagLabel.text = language.flagEmoji
        flagLabel.font = .systemFont(ofSize: 22)
        flagLabel.textAlignment = .center
        flagLabel.translatesAutoresizingMaskIntoConstraints = false
        flagContainer.addSubview(flagLabel)

        nativeNameLabel.text = language.nativeName
        nativeNameLabel.font = LocalizationManager.shared.uiFont(size: 16, weight: .bold, rounded: true, language: language)
        nativeNameLabel.textColor = .label
        nativeNameLabel.translatesAutoresizingMaskIntoConstraints = false

        englishNameLabel.text = language.englishName
        englishNameLabel.font = LocalizationManager.shared.uiFont(size: 12, weight: .medium, rounded: true, language: .english)
        englishNameLabel.textColor = .secondaryLabel
        englishNameLabel.translatesAutoresizingMaskIntoConstraints = false

        let nameStack = UIStackView(arrangedSubviews: [nativeNameLabel, englishNameLabel])
        nameStack.axis = .vertical
        nameStack.spacing = 2
        nameStack.alignment = .leading
        nameStack.translatesAutoresizingMaskIntoConstraints = false
        cardView.addSubview(nameStack)

        selectedBadgeLabel.font = .systemFont(ofSize: 11, weight: .bold)
        selectedBadgeLabel.textColor = .white
        selectedBadgeLabel.backgroundColor = accentColor
        selectedBadgeLabel.textAlignment = .center
        selectedBadgeLabel.layer.cornerRadius = 11
        selectedBadgeLabel.clipsToBounds = true
        selectedBadgeLabel.isHidden = true
        selectedBadgeLabel.translatesAutoresizingMaskIntoConstraints = false
        cardView.addSubview(selectedBadgeLabel)

        checkCircle.layer.cornerRadius = 12
        checkCircle.layer.borderWidth = 1.5
        checkCircle.layer.borderColor = UIColor.separator.cgColor
        checkCircle.backgroundColor = .clear
        checkCircle.translatesAutoresizingMaskIntoConstraints = false
        cardView.addSubview(checkCircle)

        let checkCfg = UIImage.SymbolConfiguration(pointSize: 11, weight: .bold)
        checkIcon.image = UIImage(systemName: "checkmark", withConfiguration: checkCfg)
        checkIcon.tintColor = .white
        checkIcon.contentMode = .scaleAspectFit
        checkIcon.isHidden = true
        checkIcon.translatesAutoresizingMaskIntoConstraints = false
        checkCircle.addSubview(checkIcon)

        NSLayoutConstraint.activate([
            cardView.topAnchor.constraint(equalTo: topAnchor),
            cardView.leadingAnchor.constraint(equalTo: leadingAnchor),
            cardView.trailingAnchor.constraint(equalTo: trailingAnchor),
            cardView.bottomAnchor.constraint(equalTo: bottomAnchor),
            cardView.heightAnchor.constraint(greaterThanOrEqualToConstant: 66),

            flagContainer.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: 14),
            flagContainer.centerYAnchor.constraint(equalTo: cardView.centerYAnchor),
            flagContainer.widthAnchor.constraint(equalToConstant: 42),
            flagContainer.heightAnchor.constraint(equalToConstant: 42),

            flagLabel.centerXAnchor.constraint(equalTo: flagContainer.centerXAnchor),
            flagLabel.centerYAnchor.constraint(equalTo: flagContainer.centerYAnchor),

            nameStack.leadingAnchor.constraint(equalTo: flagContainer.trailingAnchor, constant: 13),
            nameStack.centerYAnchor.constraint(equalTo: cardView.centerYAnchor),
            nameStack.trailingAnchor.constraint(lessThanOrEqualTo: selectedBadgeLabel.leadingAnchor, constant: -8),

            checkCircle.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -14),
            checkCircle.centerYAnchor.constraint(equalTo: cardView.centerYAnchor),
            checkCircle.widthAnchor.constraint(equalToConstant: 24),
            checkCircle.heightAnchor.constraint(equalToConstant: 24),

            checkIcon.centerXAnchor.constraint(equalTo: checkCircle.centerXAnchor),
            checkIcon.centerYAnchor.constraint(equalTo: checkCircle.centerYAnchor),

            selectedBadgeLabel.trailingAnchor.constraint(equalTo: checkCircle.leadingAnchor, constant: -10),
            selectedBadgeLabel.centerYAnchor.constraint(equalTo: cardView.centerYAnchor),
            selectedBadgeLabel.heightAnchor.constraint(equalToConstant: 22),
            selectedBadgeLabel.widthAnchor.constraint(greaterThanOrEqualToConstant: 64)
        ])
    }

    func updateSelection(isSelected: Bool, selectedBadgeText: String, badgeLanguage: AppLanguage) {
        selectedBadgeLabel.text = "  \(selectedBadgeText)  "
        selectedBadgeLabel.font = LocalizationManager.shared.uiFont(size: 11, weight: .bold, rounded: true, language: badgeLanguage)

        UIView.animate(withDuration: 0.2) {
            if isSelected {
                self.cardView.backgroundColor = self.accentColor.withAlphaComponent(0.09)
                self.cardView.layer.borderColor = self.accentColor.cgColor
                self.cardView.layer.borderWidth = 1.8
                self.flagContainer.backgroundColor = self.accentColor.withAlphaComponent(0.16)
                self.selectedBadgeLabel.isHidden = false
                self.checkCircle.backgroundColor = self.accentColor
                self.checkCircle.layer.borderWidth = 0
                self.checkIcon.isHidden = false
            } else {
                self.cardView.backgroundColor = .secondarySystemGroupedBackground
                self.cardView.layer.borderColor = UIColor.separator.withAlphaComponent(0.35).cgColor
                self.cardView.layer.borderWidth = 1.0
                self.flagContainer.backgroundColor = .tertiarySystemGroupedBackground
                self.selectedBadgeLabel.isHidden = true
                self.checkCircle.backgroundColor = .clear
                self.checkCircle.layer.borderColor = UIColor.separator.cgColor
                self.checkCircle.layer.borderWidth = 1.5
                self.checkIcon.isHidden = true
            }
        }
    }

    override var isHighlighted: Bool {
        didSet {
            UIView.animate(withDuration: 0.1) {
                self.cardView.transform = self.isHighlighted ? CGAffineTransform(scaleX: 0.98, y: 0.98) : .identity
                self.cardView.alpha = self.isHighlighted ? 0.85 : 1.0
            }
        }
    }
}
