//
//  PermissionPrimerViewController.swift
//  Cleanify
//

import UIKit
import Photos
import Contacts

final class PermissionPrimerViewController: UIViewController {

    static func needsAnyPermission() -> Bool {
        let photoStatus = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        let contactStatus = CNContactStore.authorizationStatus(for: .contacts)
        return photoStatus == .notDetermined || contactStatus == .notDetermined
    }

    private let scrollView = UIScrollView()
    private let contentView = UIView()

    private let heroBadge = UIView()
    private let heroIcon = UIImageView()
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()

    private let cardsStack = UIStackView()
    private let allowButton = UIButton(type: .system)
    private let allowSpinner = UIActivityIndicatorView(style: .medium)
    private let laterButton = UIButton(type: .system)

    private let bannerContainerView = UIView()
    private var bannerHeightConstraint: NSLayoutConstraint!
    private var bannerAdHelper: CommonBannerAdHelper?

    private var isRequesting = false
    private let accentBlue = UIColor(red: 37/255, green: 99/255, blue: 235/255, alpha: 1.0)

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemGroupedBackground
        setupUI()
        setupConstraints()

        bannerAdHelper = CommonBannerAdHelper(
            containerView: bannerContainerView,
            viewController: self,
            heightConstraint: bannerHeightConstraint,
            analyticsPlacement: "permission_primer_banner",
            preloadNextOnDisplay: false
        )
        bannerAdHelper?.fetchRemoteConfigAndLoadBannerAd()
        AdManager.shared.preloadNativeAd(
            placementIdKey: "main_preload_native_id",
            toggleKey: "main_banner_show",
            fallbackPlacementIdKeys: ["sub_native_id"]
        )
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        AnalyticsManager.shared.logEvent("permission_primer_viewed")
    }

    // MARK: - UI Setup

    private func setupUI() {
        scrollView.showsVerticalScrollIndicator = false
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)

        contentView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(contentView)

        heroBadge.backgroundColor = accentBlue.withAlphaComponent(0.12)
        heroBadge.layer.cornerRadius = 36
        heroBadge.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(heroBadge)

        let iconCfg = UIImage.SymbolConfiguration(pointSize: 32, weight: .bold)
        heroIcon.image = UIImage(systemName: "lock.shield.fill", withConfiguration: iconCfg)
        heroIcon.tintColor = accentBlue
        heroIcon.contentMode = .scaleAspectFit
        heroIcon.translatesAutoresizingMaskIntoConstraints = false
        heroBadge.addSubview(heroIcon)

        let deviceName = LocalizationManager.shared.localizedDeviceName()
        titleLabel.text = L("perm.title")
        titleLabel.font = UIFont.roundedFont(ofSize: 28, weight: .bold)
        titleLabel.textColor = .label
        titleLabel.textAlignment = .center
        titleLabel.numberOfLines = 0
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(titleLabel)

        subtitleLabel.text = LF("perm.subtitle", deviceName)
        subtitleLabel.font = UIFont.roundedFont(ofSize: 15, weight: .medium)
        subtitleLabel.textColor = .secondaryLabel
        subtitleLabel.textAlignment = .center
        subtitleLabel.numberOfLines = 0
        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(subtitleLabel)

        cardsStack.axis = .vertical
        cardsStack.spacing = 12
        cardsStack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(cardsStack)

        cardsStack.addArrangedSubview(PermissionInfoCard(
            iconName: "photo.on.rectangle.angled",
            iconColor: .systemGreen,
            title: L("perm.card1_title"),
            subtitle: L("perm.card1_desc")
        ))
        cardsStack.addArrangedSubview(PermissionInfoCard(
            iconName: "person.crop.circle.fill",
            iconColor: .systemPurple,
            title: L("perm.card2_title"),
            subtitle: L("perm.card2_desc")
        ))
        cardsStack.addArrangedSubview(PermissionInfoCard(
            iconName: "iphone.badge.checkmark",
            iconColor: accentBlue,
            title: L("perm.card3_title"),
            subtitle: L("perm.card3_desc")
        ))

        allowButton.backgroundColor = accentBlue
        allowButton.setTitle(L("perm.allow_btn"), for: .normal)
        allowButton.setTitleColor(.white, for: .normal)
        allowButton.titleLabel?.font = UIFont.roundedFont(ofSize: 17, weight: .bold)
        allowButton.layer.cornerRadius = 26
        allowButton.layer.shadowColor = accentBlue.cgColor
        allowButton.layer.shadowOpacity = 0.28
        allowButton.layer.shadowRadius = 10
        allowButton.layer.shadowOffset = CGSize(width: 0, height: 4)
        allowButton.addTarget(self, action: #selector(didTapAllow), for: .touchUpInside)
        allowButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(allowButton)

        allowSpinner.color = .white
        allowSpinner.hidesWhenStopped = true
        allowSpinner.translatesAutoresizingMaskIntoConstraints = false
        allowButton.addSubview(allowSpinner)

        laterButton.setTitle(L("perm.later_btn"), for: .normal)
        laterButton.setTitleColor(.secondaryLabel, for: .normal)
        laterButton.titleLabel?.font = UIFont.roundedFont(ofSize: 15, weight: .semibold)
        laterButton.addTarget(self, action: #selector(didTapLater), for: .touchUpInside)
        laterButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(laterButton)

        OnboardingTransitionHelper.styleBannerContainer(bannerContainerView, backgroundColor: .systemGroupedBackground)
        view.addSubview(bannerContainerView)
    }

    private func setupConstraints() {
        bannerHeightConstraint = bannerContainerView.heightAnchor.constraint(equalToConstant: 0)
        let laterAboveBanner = laterButton.bottomAnchor.constraint(equalTo: bannerContainerView.topAnchor, constant: -8)
        laterAboveBanner.priority = .defaultHigh

        NSLayoutConstraint.activate([
            bannerContainerView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            bannerContainerView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            bannerContainerView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            bannerHeightConstraint,

            laterButton.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            laterButton.heightAnchor.constraint(equalToConstant: 32),
            laterButton.bottomAnchor.constraint(lessThanOrEqualTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -8),
            laterAboveBanner,

            allowButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            allowButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            allowButton.heightAnchor.constraint(equalToConstant: 54),
            allowButton.bottomAnchor.constraint(equalTo: laterButton.topAnchor, constant: -8),

            allowSpinner.centerXAnchor.constraint(equalTo: allowButton.centerXAnchor),
            allowSpinner.centerYAnchor.constraint(equalTo: allowButton.centerYAnchor),

            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: allowButton.topAnchor, constant: -12),

            contentView.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            contentView.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            contentView.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            contentView.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            contentView.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),

            heroBadge.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 20),
            heroBadge.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
            heroBadge.widthAnchor.constraint(equalToConstant: 68),
            heroBadge.heightAnchor.constraint(equalToConstant: 68),

            heroIcon.centerXAnchor.constraint(equalTo: heroBadge.centerXAnchor),
            heroIcon.centerYAnchor.constraint(equalTo: heroBadge.centerYAnchor),

            titleLabel.topAnchor.constraint(equalTo: heroBadge.bottomAnchor, constant: 14),
            titleLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 24),
            titleLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -24),

            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 8),
            subtitleLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 28),
            subtitleLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -28),

            cardsStack.topAnchor.constraint(equalTo: subtitleLabel.bottomAnchor, constant: 20),
            cardsStack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 20),
            cardsStack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -20),
            cardsStack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -12)
        ])
    }

    // MARK: - Actions

    @objc private func didTapAllow() {
        guard !isRequesting else { return }
        isRequesting = true
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        allowButton.setTitle("", for: .normal)
        allowSpinner.startAnimating()
        laterButton.isEnabled = false

        requestPhotoIfNeeded { [weak self] in
            self?.requestContactsIfNeeded { [weak self] in
                DispatchQueue.main.async {
                    self?.proceedToHome()
                }
            }
        }
    }

    @objc private func didTapLater() {
        guard !isRequesting else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        AnalyticsManager.shared.logEvent("permission_primer_skipped")
        proceedToHome()
    }

    private func requestPhotoIfNeeded(completion: @escaping () -> Void) {
        let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        guard status == .notDetermined else {
            completion()
            return
        }
        PHPhotoLibrary.requestAuthorization(for: .readWrite) { _ in
            DispatchQueue.main.async {
                completion()
            }
        }
    }

    private func requestContactsIfNeeded(completion: @escaping () -> Void) {
        let status = CNContactStore.authorizationStatus(for: .contacts)
        guard status == .notDetermined else {
            completion()
            return
        }
        CNContactStore().requestAccess(for: .contacts) { _, _ in
            DispatchQueue.main.async {
                completion()
            }
        }
    }

    private func proceedToHome() {
        AnalyticsManager.shared.logEvent("permission_primer_completed")
        UserDefaults.standard.set(true, forKey: "onboarding_completed")
        guard let window = view.window else { return }
        UIView.transition(with: window, duration: 0.45, options: .transitionCrossDissolve, animations: {
            window.rootViewController = RootContainerVC()
        })
    }
}

private final class PermissionInfoCard: UIView {
    init(iconName: String, iconColor: UIColor, title: String, subtitle: String) {
        super.init(frame: .zero)
        backgroundColor = .secondarySystemGroupedBackground
        layer.cornerRadius = 16
        layer.cornerCurve = .continuous

        let iconBox = UIView()
        iconBox.backgroundColor = iconColor.withAlphaComponent(0.14)
        iconBox.layer.cornerRadius = 12
        iconBox.translatesAutoresizingMaskIntoConstraints = false
        addSubview(iconBox)

        let iconView = UIImageView(image: UIImage(systemName: iconName))
        iconView.tintColor = iconColor
        iconView.contentMode = .scaleAspectFit
        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconBox.addSubview(iconView)

        let titleLbl = UILabel()
        titleLbl.text = title
        titleLbl.font = UIFont.roundedFont(ofSize: 16, weight: .bold)
        titleLbl.textColor = .label
        titleLbl.numberOfLines = 0
        titleLbl.translatesAutoresizingMaskIntoConstraints = false
        addSubview(titleLbl)

        let subLbl = UILabel()
        subLbl.text = subtitle
        subLbl.font = UIFont.roundedFont(ofSize: 13, weight: .medium)
        subLbl.textColor = .secondaryLabel
        subLbl.numberOfLines = 0
        subLbl.translatesAutoresizingMaskIntoConstraints = false
        addSubview(subLbl)

        NSLayoutConstraint.activate([
            iconBox.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            iconBox.centerYAnchor.constraint(equalTo: centerYAnchor),
            iconBox.widthAnchor.constraint(equalToConstant: 44),
            iconBox.heightAnchor.constraint(equalToConstant: 44),

            iconView.centerXAnchor.constraint(equalTo: iconBox.centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: iconBox.centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 22),
            iconView.heightAnchor.constraint(equalToConstant: 22),

            titleLbl.topAnchor.constraint(equalTo: topAnchor, constant: 14),
            titleLbl.leadingAnchor.constraint(equalTo: iconBox.trailingAnchor, constant: 12),
            titleLbl.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),

            subLbl.topAnchor.constraint(equalTo: titleLbl.bottomAnchor, constant: 3),
            subLbl.leadingAnchor.constraint(equalTo: titleLbl.leadingAnchor),
            subLbl.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            subLbl.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -14)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}
