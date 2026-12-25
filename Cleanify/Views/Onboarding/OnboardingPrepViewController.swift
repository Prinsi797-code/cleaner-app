//
//  OnboardingPrepViewController.swift
//  Cleanify
//

import UIKit

final class OnboardingPrepViewController: UIViewController {

    private let selectedGoalTitle: String
    private let analyticsGoalName: String

    private let scrollView = UIScrollView()
    private let contentView = UIView()

    private let badgeView = UIView()
    private let badgeIconView = UIImageView()
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()

    private let stepsCardView = UIView()
    private let progressBar = UIProgressView(progressViewStyle: .default)
    private let stepsStack = UIStackView()
    private var stepRows: [PrepStepRowView] = []

    private let nativeAdContainer = UIView()
    private var nativeAdHeightConstraint: NSLayoutConstraint!
    private var nativeAdHelper: SubNativeAdHelper?

    private let continueButton = UIButton(type: .system)
    private var isSetupReady = false
    private let accentBlue = UIColor(red: 37/255, green: 99/255, blue: 235/255, alpha: 1.0)

    init(selectedGoalTitle: String, analyticsGoalName: String) {
        self.selectedGoalTitle = selectedGoalTitle
        self.analyticsGoalName = analyticsGoalName
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemGroupedBackground
        setupUI()
        setupConstraints()
        loadNativeAd()

        if PermissionPrimerViewController.needsAnyPermission() {
            CommonBannerAdHelper.preloadNextBanner(from: self)
        } else {
            AdManager.shared.preloadNativeAd(
                placementIdKey: "main_preload_native_id",
                toggleKey: "main_banner_show",
                fallbackPlacementIdKeys: ["sub_native_id"]
            )
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        AnalyticsManager.shared.logEvent("onboarding_prep_viewed", parameters: [
            "goal": analyticsGoalName
        ])
        startPreparationSequence()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        nativeAdHelper?.collapse()
    }

    // MARK: - Native Ad

    private func loadNativeAd() {
        let isSmallHeight = UIScreen.main.bounds.height < 740
        let helper = SubNativeAdHelper(
            containerView: nativeAdContainer,
            viewController: self,
            heightConstraint: nativeAdHeightConstraint,
            toggleKey: "sub_native_show",
            placementIdKey: "sub_native_id",
            fallbackPlacementIdKeys: ["main_preload_native_id"],
            analyticsPlacement: "onboarding_prep_native",
            requestKey: "onboarding_prep_native",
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

    // MARK: - UI Setup

    private func setupUI() {
        scrollView.showsVerticalScrollIndicator = false
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)

        contentView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(contentView)

        badgeView.backgroundColor = accentBlue.withAlphaComponent(0.12)
        badgeView.layer.cornerRadius = 30
        badgeView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(badgeView)

        let iconCfg = UIImage.SymbolConfiguration(pointSize: 26, weight: .bold)
        badgeIconView.image = UIImage(systemName: "wand.and.stars", withConfiguration: iconCfg)
        badgeIconView.tintColor = accentBlue
        badgeIconView.contentMode = .scaleAspectFit
        badgeIconView.translatesAutoresizingMaskIntoConstraints = false
        badgeView.addSubview(badgeIconView)

        let deviceName = LocalizationManager.shared.localizedDeviceName()
        titleLabel.text = LF("prep.title", deviceName)
        titleLabel.font = UIFont.roundedFont(ofSize: 26, weight: .bold)
        titleLabel.textColor = .label
        titleLabel.textAlignment = .center
        titleLabel.numberOfLines = 0
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(titleLabel)

        subtitleLabel.text = LF("prep.subtitle", selectedGoalTitle)
        subtitleLabel.font = UIFont.roundedFont(ofSize: 15, weight: .medium)
        subtitleLabel.textColor = .secondaryLabel
        subtitleLabel.textAlignment = .center
        subtitleLabel.numberOfLines = 0
        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(subtitleLabel)

        stepsCardView.backgroundColor = .secondarySystemGroupedBackground
        stepsCardView.layer.cornerRadius = 18
        stepsCardView.layer.cornerCurve = .continuous
        stepsCardView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(stepsCardView)

        progressBar.progressTintColor = accentBlue
        progressBar.trackTintColor = accentBlue.withAlphaComponent(0.15)
        progressBar.layer.cornerRadius = 3
        progressBar.clipsToBounds = true
        progressBar.setProgress(0.12, animated: false)
        progressBar.translatesAutoresizingMaskIntoConstraints = false
        stepsCardView.addSubview(progressBar)

        stepsStack.axis = .vertical
        stepsStack.spacing = 12
        stepsStack.translatesAutoresizingMaskIntoConstraints = false
        stepsCardView.addSubview(stepsStack)

        let stepTitles = [
            L("prep.step1"),
            L("prep.step2"),
            L("prep.step3")
        ]
        for stepText in stepTitles {
            let row = PrepStepRowView(title: stepText, accentColor: accentBlue)
            stepsStack.addArrangedSubview(row)
            stepRows.append(row)
        }

        nativeAdContainer.backgroundColor = .secondarySystemGroupedBackground
        nativeAdContainer.layer.cornerRadius = 16
        nativeAdContainer.layer.cornerCurve = .continuous
        nativeAdContainer.clipsToBounds = true
        nativeAdContainer.isHidden = true
        nativeAdContainer.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(nativeAdContainer)

        continueButton.backgroundColor = accentBlue
        continueButton.setTitle(L("prep.setting_up"), for: .normal)
        continueButton.setTitleColor(.white, for: .normal)
        continueButton.tintColor = .white
        continueButton.titleLabel?.font = UIFont.roundedFont(ofSize: 17, weight: .bold)
        continueButton.layer.cornerRadius = 26
        continueButton.alpha = 0.55
        continueButton.isEnabled = false
        continueButton.addTarget(self, action: #selector(didTapContinue), for: .touchUpInside)
        continueButton.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(continueButton)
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

            badgeView.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 22),
            badgeView.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
            badgeView.widthAnchor.constraint(equalToConstant: 60),
            badgeView.heightAnchor.constraint(equalToConstant: 60),

            badgeIconView.centerXAnchor.constraint(equalTo: badgeView.centerXAnchor),
            badgeIconView.centerYAnchor.constraint(equalTo: badgeView.centerYAnchor),

            titleLabel.topAnchor.constraint(equalTo: badgeView.bottomAnchor, constant: 14),
            titleLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 24),
            titleLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -24),

            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 6),
            subtitleLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 28),
            subtitleLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -28),

            stepsCardView.topAnchor.constraint(equalTo: subtitleLabel.bottomAnchor, constant: 18),
            stepsCardView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 20),
            stepsCardView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -20),

            progressBar.topAnchor.constraint(equalTo: stepsCardView.topAnchor, constant: 16),
            progressBar.leadingAnchor.constraint(equalTo: stepsCardView.leadingAnchor, constant: 16),
            progressBar.trailingAnchor.constraint(equalTo: stepsCardView.trailingAnchor, constant: -16),
            progressBar.heightAnchor.constraint(equalToConstant: 6),

            stepsStack.topAnchor.constraint(equalTo: progressBar.bottomAnchor, constant: 16),
            stepsStack.leadingAnchor.constraint(equalTo: stepsCardView.leadingAnchor, constant: 16),
            stepsStack.trailingAnchor.constraint(equalTo: stepsCardView.trailingAnchor, constant: -16),
            stepsStack.bottomAnchor.constraint(equalTo: stepsCardView.bottomAnchor, constant: -16),

            nativeAdContainer.topAnchor.constraint(equalTo: stepsCardView.bottomAnchor, constant: 16),
            nativeAdContainer.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            nativeAdContainer.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            nativeAdHeightConstraint,

            continueButton.topAnchor.constraint(equalTo: nativeAdContainer.bottomAnchor, constant: 20),
            continueButton.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 20),
            continueButton.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -20),
            continueButton.heightAnchor.constraint(equalToConstant: 54),
            continueButton.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -20)
        ])
    }

    // MARK: - Animation Sequence

    private func startPreparationSequence() {
        guard !isSetupReady else { return }

        stepRows.first?.setActive()

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) { [weak self] in
            guard let self = self else { return }
            self.stepRows[0].setCompleted()
            self.stepRows[1].setActive()
            UIView.animate(withDuration: 0.35) {
                self.progressBar.setProgress(0.45, animated: true)
            }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            guard let self = self else { return }
            self.stepRows[1].setCompleted()
            self.stepRows[2].setActive()
            UIView.animate(withDuration: 0.35) {
                self.progressBar.setProgress(0.78, animated: true)
            }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.9) { [weak self] in
            guard let self = self else { return }
            self.stepRows[2].setCompleted()
            self.isSetupReady = true
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            self.continueButton.setTitle(L("prep.ready_btn"), for: .normal)
            let arrowCfg = UIImage.SymbolConfiguration(pointSize: 15, weight: .bold)
            self.continueButton.setImage(UIImage(systemName: "arrow.right", withConfiguration: arrowCfg), for: .normal)
            self.continueButton.semanticContentAttribute = .forceRightToLeft
            self.continueButton.isEnabled = true

            UIView.animate(withDuration: 0.3) {
                self.progressBar.setProgress(1.0, animated: true)
                self.continueButton.alpha = 1.0
            }
        }
    }

    @objc private func didTapContinue() {
        guard isSetupReady else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        nativeAdHelper?.collapse()

        if PermissionPrimerViewController.needsAnyPermission() {
            OnboardingTransitionHelper.pushRoot(from: self, to: PermissionPrimerViewController())
        } else {
            UserDefaults.standard.set(true, forKey: "onboarding_completed")
            if let window = view.window {
                UIView.transition(with: window, duration: 0.35, options: .transitionCrossDissolve, animations: {
                    window.rootViewController = RootContainerVC()
                })
            }
        }
    }
}

private final class PrepStepRowView: UIView {
    private let statusIcon = UIImageView()
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let titleLabel = UILabel()
    private let accentColor: UIColor

    init(title: String, accentColor: UIColor) {
        self.accentColor = accentColor
        super.init(frame: .zero)
        setup(title: title)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup(title: String) {
        statusIcon.image = UIImage(systemName: "circle")
        statusIcon.tintColor = .tertiaryLabel
        statusIcon.contentMode = .scaleAspectFit
        statusIcon.translatesAutoresizingMaskIntoConstraints = false
        addSubview(statusIcon)

        spinner.color = accentColor
        spinner.hidesWhenStopped = true
        spinner.transform = CGAffineTransform(scaleX: 0.8, y: 0.8)
        spinner.translatesAutoresizingMaskIntoConstraints = false
        addSubview(spinner)

        titleLabel.text = title
        titleLabel.font = UIFont.roundedFont(ofSize: 14, weight: .medium)
        titleLabel.textColor = .secondaryLabel
        titleLabel.numberOfLines = 0
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(titleLabel)

        NSLayoutConstraint.activate([
            statusIcon.leadingAnchor.constraint(equalTo: leadingAnchor),
            statusIcon.centerYAnchor.constraint(equalTo: centerYAnchor),
            statusIcon.widthAnchor.constraint(equalToConstant: 22),
            statusIcon.heightAnchor.constraint(equalToConstant: 22),

            spinner.centerXAnchor.constraint(equalTo: statusIcon.centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: statusIcon.centerYAnchor),

            titleLabel.leadingAnchor.constraint(equalTo: statusIcon.trailingAnchor, constant: 12),
            titleLabel.trailingAnchor.constraint(equalTo: trailingAnchor),
            titleLabel.topAnchor.constraint(equalTo: topAnchor, constant: 2),
            titleLabel.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -2)
        ])
    }

    func setActive() {
        statusIcon.isHidden = true
        spinner.startAnimating()
        titleLabel.textColor = .label
        titleLabel.font = UIFont.roundedFont(ofSize: 14, weight: .semibold)
    }

    func setCompleted() {
        spinner.stopAnimating()
        statusIcon.isHidden = false
        statusIcon.image = UIImage(systemName: "checkmark.circle.fill")
        statusIcon.tintColor = UIColor(red: 34/255, green: 197/255, blue: 94/255, alpha: 1.0)
        titleLabel.textColor = .label
    }
}
