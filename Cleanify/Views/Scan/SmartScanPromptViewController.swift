//
//  SmartScanPromptViewController.swift
//  Cleanify
//

import UIKit

final class SmartScanPromptViewController: UIViewController {

    private let titleText: String
    private let messageText: String
    private let watchButtonTitle: String
    private let watchSubtitleText: String
    private let proSubtitleText: String
    private let iconSystemName: String
    private let onWatchAd: () -> Void
    private let onUpgradePremium: () -> Void

    private let accentBlue = UIColor(red: 37/255, green: 99/255, blue: 235/255, alpha: 1.0)
    private let accentGold = UIColor(red: 245/255, green: 158/255, blue: 11/255, alpha: 1.0)

    private let dimView = UIView()
    private let sheetView = UIView()
    private var sheetBottomConstraint: NSLayoutConstraint!

    private let grabberView = UIView()
    private let headerIconView = UIView()
    private let headerIconImage = UIImageView()
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let closeButton = UIButton(type: .system)

    private let watchOptionControl = UIControl()
    private let proOptionControl = UIControl()
    private let maybeLaterButton = UIButton(type: .system)

    private var initialPanTranslationY: CGFloat = 0

    init(
        title: String,
        message: String,
        watchTitle: String,
        watchSubtitle: String = L("scan.prompt_watch_sub"),
        proSubtitle: String = L("scan.prompt_pro_sub"),
        iconSystemName: String = "sparkles",
        onWatchAd: @escaping () -> Void,
        onUpgradePremium: @escaping () -> Void
    ) {
        self.titleText = title
        self.messageText = message
        self.watchButtonTitle = watchTitle
        self.watchSubtitleText = watchSubtitle
        self.proSubtitleText = proSubtitle
        self.iconSystemName = iconSystemName
        self.onWatchAd = onWatchAd
        self.onUpgradePremium = onUpgradePremium
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .overFullScreen
        modalTransitionStyle = .crossDissolve
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        setupConstraints()
        setupGestures()
        updateSheetAppearanceForCurrentTheme()
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if traitCollection.hasDifferentColorAppearance(comparedTo: previousTraitCollection) {
            updateSheetAppearanceForCurrentTheme()
        }
    }

    private func updateSheetAppearanceForCurrentTheme() {
        let isDark = traitCollection.userInterfaceStyle == .dark
        sheetView.layer.masksToBounds = false
        if isDark {
            sheetView.backgroundColor = .secondarySystemBackground
            sheetView.layer.borderWidth = 0.8
            sheetView.layer.borderColor = UIColor.white.withAlphaComponent(0.16).cgColor
            sheetView.layer.shadowColor = UIColor(red: 120/255, green: 165/255, blue: 255/255, alpha: 1.0).cgColor
            sheetView.layer.shadowOpacity = 0.32
            sheetView.layer.shadowRadius = 24
            sheetView.layer.shadowOffset = CGSize(width: 0, height: -8)
        } else {
            sheetView.backgroundColor = .systemBackground
            sheetView.layer.borderWidth = 0
            sheetView.layer.borderColor = UIColor.clear.cgColor
            sheetView.layer.shadowColor = UIColor.black.cgColor
            sheetView.layer.shadowOpacity = 0.34
            sheetView.layer.shadowRadius = 28
            sheetView.layer.shadowOffset = CGSize(width: 0, height: -10)
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        animateIn()
    }

    private func setupUI() {
        view.backgroundColor = .clear

        // Dim backdrop
        dimView.backgroundColor = UIColor.black.withAlphaComponent(0.42)
        dimView.alpha = 0
        dimView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(dimView)

        // Bottom Sheet
        sheetView.backgroundColor = .systemBackground
        sheetView.layer.cornerRadius = 30
        sheetView.layer.cornerCurve = .continuous
        sheetView.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        sheetView.layer.masksToBounds = false
        sheetView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(sheetView)

        // Grabber
        grabberView.backgroundColor = .tertiaryLabel.withAlphaComponent(0.5)
        grabberView.layer.cornerRadius = 2.5
        grabberView.translatesAutoresizingMaskIntoConstraints = false
        sheetView.addSubview(grabberView)

        // Header Icon
        headerIconView.backgroundColor = accentBlue.withAlphaComponent(0.12)
        headerIconView.layer.cornerRadius = 14
        headerIconView.layer.cornerCurve = .continuous
        headerIconView.translatesAutoresizingMaskIntoConstraints = false
        sheetView.addSubview(headerIconView)

        let iconCfg = UIImage.SymbolConfiguration(pointSize: 22, weight: .semibold)
        headerIconImage.image = UIImage(systemName: iconSystemName, withConfiguration: iconCfg)
        headerIconImage.tintColor = accentBlue
        headerIconImage.contentMode = .scaleAspectFit
        headerIconImage.translatesAutoresizingMaskIntoConstraints = false
        headerIconView.addSubview(headerIconImage)

        // Title & Subtitle
        titleLabel.text = titleText
        titleLabel.font = UIFont.roundedFont(ofSize: 22, weight: .bold)
        titleLabel.textColor = .label
        titleLabel.numberOfLines = 1
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        sheetView.addSubview(titleLabel)

        subtitleLabel.text = messageText
        subtitleLabel.font = UIFont.roundedFont(ofSize: 13.5, weight: .medium)
        subtitleLabel.textColor = .secondaryLabel
        subtitleLabel.numberOfLines = 2
        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        sheetView.addSubview(subtitleLabel)

        // Close button
        let closeCfg = UIImage.SymbolConfiguration(pointSize: 13, weight: .bold)
        closeButton.setImage(UIImage(systemName: "xmark", withConfiguration: closeCfg), for: .normal)
        closeButton.tintColor = .secondaryLabel
        closeButton.backgroundColor = .secondarySystemFill
        closeButton.layer.cornerRadius = 16
        closeButton.translatesAutoresizingMaskIntoConstraints = false
        closeButton.addTarget(self, action: #selector(didTapCancel), for: .touchUpInside)
        sheetView.addSubview(closeButton)

        // Option 1: Watch Ad & Scan (Primary clean solid card)
        configureOptionCard(
            watchOptionControl,
            backgroundColor: accentBlue,
            borderColor: .clear,
            iconName: "play.fill",
            iconTint: accentBlue,
            iconBg: .white,
            title: watchButtonTitle,
            titleColor: .white,
            subtitle: watchSubtitleText,
            subtitleColor: UIColor.white.withAlphaComponent(0.84),
            badgeText: L("common.free_badge"),
            badgeBg: UIColor.white.withAlphaComponent(0.22),
            badgeColor: .white,
            chevronColor: UIColor.white.withAlphaComponent(0.85)
        )
        watchOptionControl.addTarget(self, action: #selector(didTapWatchAd), for: .touchUpInside)
        watchOptionControl.addTarget(self, action: #selector(touchDown(_:)), for: .touchDown)
        watchOptionControl.addTarget(self, action: #selector(touchUp(_:)), for: [.touchUpOutside, .touchCancel, .touchDragExit])
        sheetView.addSubview(watchOptionControl)

        // Option 2: Upgrade to Premium (Secondary minimal card)
        configureOptionCard(
            proOptionControl,
            backgroundColor: .secondarySystemGroupedBackground,
            borderColor: UIColor.separator.withAlphaComponent(0.45),
            iconName: "crown.fill",
            iconTint: accentGold,
            iconBg: accentGold.withAlphaComponent(0.14),
            title: L("common.upgrade_premium"),
            titleColor: .label,
            subtitle: proSubtitleText,
            subtitleColor: .secondaryLabel,
            badgeText: L("common.pro_badge"),
            badgeBg: accentGold.withAlphaComponent(0.16),
            badgeColor: accentGold,
            chevronColor: .tertiaryLabel
        )
        proOptionControl.addTarget(self, action: #selector(didTapPremium), for: .touchUpInside)
        proOptionControl.addTarget(self, action: #selector(touchDown(_:)), for: .touchDown)
        proOptionControl.addTarget(self, action: #selector(touchUp(_:)), for: [.touchUpOutside, .touchCancel, .touchDragExit])
        sheetView.addSubview(proOptionControl)

        // Maybe later button
        maybeLaterButton.setTitle(L("common.maybe_later"), for: .normal)
        maybeLaterButton.setTitleColor(.secondaryLabel, for: .normal)
        maybeLaterButton.titleLabel?.font = UIFont.roundedFont(ofSize: 14, weight: .semibold)
        maybeLaterButton.translatesAutoresizingMaskIntoConstraints = false
        maybeLaterButton.addTarget(self, action: #selector(didTapCancel), for: .touchUpInside)
        sheetView.addSubview(maybeLaterButton)
    }

    private func configureOptionCard(
        _ control: UIControl,
        backgroundColor: UIColor,
        borderColor: UIColor,
        iconName: String,
        iconTint: UIColor,
        iconBg: UIColor,
        title: String,
        titleColor: UIColor,
        subtitle: String,
        subtitleColor: UIColor,
        badgeText: String,
        badgeBg: UIColor,
        badgeColor: UIColor,
        chevronColor: UIColor
    ) {
        control.backgroundColor = backgroundColor
        control.layer.cornerRadius = 20
        control.layer.cornerCurve = .continuous
        control.layer.borderWidth = borderColor == .clear ? 0 : 1
        control.layer.borderColor = borderColor.cgColor
        control.translatesAutoresizingMaskIntoConstraints = false

        let iconContainer = UIView()
        iconContainer.backgroundColor = iconBg
        iconContainer.layer.cornerRadius = 14
        iconContainer.layer.cornerCurve = .continuous
        iconContainer.isUserInteractionEnabled = false
        iconContainer.translatesAutoresizingMaskIntoConstraints = false
        control.addSubview(iconContainer)

        let iv = UIImageView(image: UIImage(systemName: iconName, withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .bold)))
        iv.tintColor = iconTint
        iv.contentMode = .scaleAspectFit
        iv.translatesAutoresizingMaskIntoConstraints = false
        iconContainer.addSubview(iv)

        let titleLbl = UILabel()
        titleLbl.text = title
        titleLbl.font = UIFont.roundedFont(ofSize: 16, weight: .bold)
        titleLbl.textColor = titleColor
        titleLbl.translatesAutoresizingMaskIntoConstraints = false

        let badgeLbl = UILabel()
        badgeLbl.text = badgeText
        badgeLbl.font = .systemFont(ofSize: 10, weight: .heavy)
        badgeLbl.textColor = badgeColor
        badgeLbl.backgroundColor = badgeBg
        badgeLbl.textAlignment = .center
        badgeLbl.layer.cornerRadius = 6
        badgeLbl.clipsToBounds = true
        badgeLbl.translatesAutoresizingMaskIntoConstraints = false

        let titleRow = UIStackView(arrangedSubviews: [titleLbl, badgeLbl])
        titleRow.axis = .horizontal
        titleRow.spacing = 7
        titleRow.alignment = .center
        titleRow.isUserInteractionEnabled = false
        titleRow.translatesAutoresizingMaskIntoConstraints = false

        let subtitleLbl = UILabel()
        subtitleLbl.text = subtitle
        subtitleLbl.font = UIFont.roundedFont(ofSize: 12.5, weight: .medium)
        subtitleLbl.textColor = subtitleColor
        subtitleLbl.isUserInteractionEnabled = false
        subtitleLbl.translatesAutoresizingMaskIntoConstraints = false

        let textStack = UIStackView(arrangedSubviews: [titleRow, subtitleLbl])
        textStack.axis = .vertical
        textStack.spacing = 3
        textStack.alignment = .leading
        textStack.isUserInteractionEnabled = false
        textStack.translatesAutoresizingMaskIntoConstraints = false
        control.addSubview(textStack)

        let chevron = UIImageView(image: UIImage(systemName: "chevron.right", withConfiguration: UIImage.SymbolConfiguration(pointSize: 13, weight: .bold)))
        chevron.tintColor = chevronColor
        chevron.contentMode = .scaleAspectFit
        chevron.isUserInteractionEnabled = false
        chevron.translatesAutoresizingMaskIntoConstraints = false
        control.addSubview(chevron)

        NSLayoutConstraint.activate([
            control.heightAnchor.constraint(equalToConstant: 72),

            iconContainer.leadingAnchor.constraint(equalTo: control.leadingAnchor, constant: 14),
            iconContainer.centerYAnchor.constraint(equalTo: control.centerYAnchor),
            iconContainer.widthAnchor.constraint(equalToConstant: 44),
            iconContainer.heightAnchor.constraint(equalToConstant: 44),

            iv.centerXAnchor.constraint(equalTo: iconContainer.centerXAnchor),
            iv.centerYAnchor.constraint(equalTo: iconContainer.centerYAnchor),

            badgeLbl.heightAnchor.constraint(equalToConstant: 18),
            badgeLbl.widthAnchor.constraint(greaterThanOrEqualToConstant: 36),

            textStack.leadingAnchor.constraint(equalTo: iconContainer.trailingAnchor, constant: 13),
            textStack.centerYAnchor.constraint(equalTo: control.centerYAnchor),
            textStack.trailingAnchor.constraint(lessThanOrEqualTo: chevron.leadingAnchor, constant: -10),

            chevron.trailingAnchor.constraint(equalTo: control.trailingAnchor, constant: -16),
            chevron.centerYAnchor.constraint(equalTo: control.centerYAnchor)
        ])
    }

    private func setupConstraints() {
        sheetBottomConstraint = sheetView.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: 380)

        NSLayoutConstraint.activate([
            dimView.topAnchor.constraint(equalTo: view.topAnchor),
            dimView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            dimView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            dimView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            sheetView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            sheetView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            sheetBottomConstraint,

            grabberView.topAnchor.constraint(equalTo: sheetView.topAnchor, constant: 10),
            grabberView.centerXAnchor.constraint(equalTo: sheetView.centerXAnchor),
            grabberView.widthAnchor.constraint(equalToConstant: 38),
            grabberView.heightAnchor.constraint(equalToConstant: 5),

            closeButton.topAnchor.constraint(equalTo: sheetView.topAnchor, constant: 22),
            closeButton.trailingAnchor.constraint(equalTo: sheetView.trailingAnchor, constant: -20),
            closeButton.widthAnchor.constraint(equalToConstant: 32),
            closeButton.heightAnchor.constraint(equalToConstant: 32),

            headerIconView.topAnchor.constraint(equalTo: grabberView.bottomAnchor, constant: 16),
            headerIconView.leadingAnchor.constraint(equalTo: sheetView.leadingAnchor, constant: 20),
            headerIconView.widthAnchor.constraint(equalToConstant: 48),
            headerIconView.heightAnchor.constraint(equalToConstant: 48),

            headerIconImage.centerXAnchor.constraint(equalTo: headerIconView.centerXAnchor),
            headerIconImage.centerYAnchor.constraint(equalTo: headerIconView.centerYAnchor),

            titleLabel.topAnchor.constraint(equalTo: headerIconView.topAnchor, constant: 1),
            titleLabel.leadingAnchor.constraint(equalTo: headerIconView.trailingAnchor, constant: 14),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: closeButton.leadingAnchor, constant: -10),

            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 3),
            subtitleLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            subtitleLabel.trailingAnchor.constraint(equalTo: sheetView.trailingAnchor, constant: -20),

            watchOptionControl.topAnchor.constraint(equalTo: subtitleLabel.bottomAnchor, constant: 22),
            watchOptionControl.topAnchor.constraint(greaterThanOrEqualTo: headerIconView.bottomAnchor, constant: 20),
            watchOptionControl.leadingAnchor.constraint(equalTo: sheetView.leadingAnchor, constant: 20),
            watchOptionControl.trailingAnchor.constraint(equalTo: sheetView.trailingAnchor, constant: -20),

            proOptionControl.topAnchor.constraint(equalTo: watchOptionControl.bottomAnchor, constant: 12),
            proOptionControl.leadingAnchor.constraint(equalTo: sheetView.leadingAnchor, constant: 20),
            proOptionControl.trailingAnchor.constraint(equalTo: sheetView.trailingAnchor, constant: -20),

            maybeLaterButton.topAnchor.constraint(equalTo: proOptionControl.bottomAnchor, constant: 14),
            maybeLaterButton.centerXAnchor.constraint(equalTo: sheetView.centerXAnchor),
            maybeLaterButton.heightAnchor.constraint(equalToConstant: 32),
            maybeLaterButton.bottomAnchor.constraint(equalTo: sheetView.safeAreaLayoutGuide.bottomAnchor, constant: -12)
        ])
    }

    private func setupGestures() {
        let tap = UITapGestureRecognizer(target: self, action: #selector(didTapCancel))
        dimView.addGestureRecognizer(tap)

        let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        sheetView.addGestureRecognizer(pan)
    }

    // MARK: - Animations

    private func animateIn() {
        view.layoutIfNeeded()
        sheetBottomConstraint.constant = 0
        UIView.animate(withDuration: 0.24, delay: 0, options: .curveEaseOut) {
            self.dimView.alpha = 1
        }
        UIView.animate(
            withDuration: 0.42,
            delay: 0.0,
            usingSpringWithDamping: 0.84,
            initialSpringVelocity: 0.4,
            options: .curveEaseOut
        ) {
            self.view.layoutIfNeeded()
        }
    }

    private func dismissSheet(completion: (() -> Void)? = nil) {
        sheetBottomConstraint.constant = sheetView.bounds.height + 40
        UIView.animate(withDuration: 0.22, delay: 0, options: .curveEaseIn, animations: {
            self.dimView.alpha = 0
            self.view.layoutIfNeeded()
        }) { _ in
            self.dismiss(animated: false, completion: completion)
        }
    }

    @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
        let translation = gesture.translation(in: view)
        let velocity = gesture.velocity(in: view)

        switch gesture.state {
        case .began:
            initialPanTranslationY = sheetBottomConstraint.constant
        case .changed:
            let newOffset = max(0, initialPanTranslationY + translation.y)
            sheetBottomConstraint.constant = newOffset
            let progress = min(1, newOffset / 220)
            dimView.alpha = 1 - progress
        case .ended, .cancelled:
            if sheetBottomConstraint.constant > 95 || velocity.y > 700 {
                dismissSheet()
            } else {
                sheetBottomConstraint.constant = 0
                UIView.animate(withDuration: 0.28, delay: 0, usingSpringWithDamping: 0.85, initialSpringVelocity: 0.5, options: .curveEaseOut) {
                    self.dimView.alpha = 1
                    self.view.layoutIfNeeded()
                }
            }
        default:
            break
        }
    }

    // MARK: - Actions

    @objc private func touchDown(_ sender: UIControl) {
        UIView.animate(withDuration: 0.1) {
            sender.transform = CGAffineTransform(scaleX: 0.97, y: 0.97)
        }
    }

    @objc private func touchUp(_ sender: UIControl) {
        UIView.animate(withDuration: 0.14) {
            sender.transform = .identity
        }
    }

    @objc private func didTapWatchAd() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        touchUp(watchOptionControl)
        dismissSheet { [onWatchAd] in
            onWatchAd()
        }
    }

    @objc private func didTapPremium() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        touchUp(proOptionControl)
        dismissSheet { [onUpgradePremium] in
            onUpgradePremium()
        }
    }

    @objc private func didTapCancel() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        dismissSheet()
    }
}
