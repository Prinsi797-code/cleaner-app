//
//  SettingsViewController.swift
//  Cleanify
//
//  Created by Aniket Dhandhukiya on 14/07/26.
//

import UIKit

class SettingsViewController: UIViewController {
    
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let tableView = UITableView(frame: .zero, style: .insetGrouped)
    private var sections: [SettingsSection] = []
    
    private var deviceName: String {
        return LocalizationManager.shared.localizedDeviceName()
    }
    
    struct SettingsSection {
        let title: String
        let items: [SettingsItem]
    }
    
    struct SettingsItem {
        let title: String
        let icon: String
        let iconColor: UIColor
        let type: ItemType
        
        enum ItemType {
            case recentlyDeleted
            case darkMode
            case language
            case privacyPolicy
            case privacyOptions
            case rateApp
            case shareApp
            case resetOnboarding
            case cleanupGuide
            case upgradePremium
            case currentPlan
            case restorePurchases
        }
    }
    
    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        loadSettings()
        
        NotificationCenter.default.addObserver(self, selector: #selector(premiumStatusChanged), name: .premiumStatusChanged, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(consentStatusChanged), name: .consentStatusChanged, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(languageChanged), name: .appLanguageChanged, object: nil)
    }
    
    deinit {
        NotificationCenter.default.removeObserver(self)
    }
    
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        
        self.navigationController?.setNavigationBarHidden(true, animated: animated)
    }
    
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        tableView.contentInset.bottom = 60
    }
    
    private func setupUI() {
        view.backgroundColor = .systemGroupedBackground
        
        // Custom Header Labels
        titleLabel.text = L("settings.title")
        titleLabel.font = UIFont.roundedFont(ofSize: 32, weight: .bold)
        titleLabel.textColor = .label
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(titleLabel)
        
        subtitleLabel.text = L("settings.subtitle")
        subtitleLabel.font = UIFont.roundedFont(ofSize: 15, weight: .medium)
        subtitleLabel.textColor = .secondaryLabel
        subtitleLabel.numberOfLines = 0
        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(subtitleLabel)
        
        tableView.delegate = self
        tableView.dataSource = self
        tableView.register(SettingsCell.self, forCellReuseIdentifier: "SettingsCell")
        tableView.register(SettingsToggleCell.self, forCellReuseIdentifier: "SettingsToggleCell")
        tableView.translatesAutoresizingMaskIntoConstraints = false
        tableView.showsVerticalScrollIndicator = false
        view.addSubview(tableView)
        
        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            titleLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            
            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 8),
            subtitleLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            subtitleLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
            
            tableView.topAnchor.constraint(equalTo: subtitleLabel.bottomAnchor, constant: 6),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
    }
    
    private func loadSettings() {
        var premiumItems: [SettingsItem] = []
        
        premiumItems.append(SettingsItem(title: L("settings.item_current_plan"), icon: "crown.fill", iconColor: .systemYellow, type: .currentPlan))
        
        if !PremiumManager.shared.isPremium {
            premiumItems.append(SettingsItem(title: L("settings.item_upgrade"), icon: "sparkles", iconColor: .systemYellow, type: .upgradePremium))
        }
        
        premiumItems.append(SettingsItem(title: L("settings.item_restore"), icon: "arrow.clockwise.circle.fill", iconColor: .systemBlue, type: .restorePurchases))
        
        var legalItems: [SettingsItem] = [
            SettingsItem(title: L("settings.item_privacy_policy"), icon: "hand.raised.fill", iconColor: .systemOrange, type: .privacyPolicy)
        ]
        if GoogleMobileAdsConsentManager.shared.isPrivacyOptionsRequired {
            legalItems.append(
                SettingsItem(title: L("settings.item_privacy_settings"), icon: "shield.lefthalf.filled", iconColor: .systemIndigo, type: .privacyOptions)
            )
        }
        legalItems.append(contentsOf: [
            SettingsItem(title: L("settings.item_rate"), icon: "star.fill", iconColor: .systemYellow, type: .rateApp),
            SettingsItem(title: L("settings.item_share"), icon: "square.and.arrow.up.fill", iconColor: .systemPink, type: .shareApp)
        ])
        
        sections = [
            SettingsSection(title: L("settings.sec_plan"), items: premiumItems),
            SettingsSection(title: L("settings.sec_cleanup"), items: [
                SettingsItem(title: L("settings.item_stories"), icon: "graduationcap.fill", iconColor: .systemTeal, type: .cleanupGuide)
            ]),
            SettingsSection(title: L("settings.sec_junk"), items: [
                SettingsItem(title: L("settings.item_recent_del"), icon: "trash.fill", iconColor: .systemRed, type: .recentlyDeleted)
            ]),
            SettingsSection(title: L("settings.sec_prefs"), items: [
                SettingsItem(title: L("settings.item_dark_mode"), icon: "moon.fill", iconColor: .systemBlue, type: .darkMode),
                SettingsItem(title: L("settings.item_language"), icon: "globe", iconColor: .systemGreen, type: .language)
            ]),
            SettingsSection(title: L("settings.sec_legal"), items: legalItems)
        ]
        tableView.reloadData()
    }
    
    // MARK: - Action Handlers
    
    private func showRecentlyDeletedGuide() {
        AnalyticsManager.shared.logGuideOpened(guideType: "recently_deleted")
        let alert = UIAlertController(
            title: L("settings.recent_guide_title"),
            message: L("settings.recent_guide_msg"),
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: L("settings.recent_open_photos"), style: .default, handler: { _ in
            if let url = URL(string: "photos-redirect://") {
                UIApplication.shared.open(url, options: [:], completionHandler: nil)
            }
        }))
        alert.addAction(UIAlertAction(title: L("common.got_it"), style: .cancel))
        present(alert, animated: true)
    }
    
    private func showLanguageSelector() {
        let langVC = LanguageSelectionViewController(isSettingsMode: true)
        langVC.modalPresentationStyle = .fullScreen
        present(langVC, animated: true)
    }
    
    private func triggerShare() {
        AnalyticsManager.shared.logShareClicked()
        let text = LF("settings.share_text", deviceName)
        let url = URL(string: "https://apps.apple.com/app/id6760296662")!
        let items: [Any] = [text, url]
        let ac = UIActivityViewController(activityItems: items, applicationActivities: nil)
        present(ac, animated: true)
    }
    
    private func triggerRate() {
        AnalyticsManager.shared.logRateUsClicked()
        if let url = URL(string: "itms-apps://itunes.apple.com/app/id6760296662?action=write-review") {
            UIApplication.shared.open(url, options: [:], completionHandler: nil)
        }
    }
    
    private func showWebLink(title: String, urlString: String) {
        AnalyticsManager.shared.logPrivacyClicked()
        if let url = URL(string: urlString) {
            UIApplication.shared.open(url, options: [:], completionHandler: nil)
        }
    }
    
    private func presentPrivacyOptions() {
        Task {
            do {
                try await GoogleMobileAdsConsentManager.shared.presentPrivacyOptionsForm(from: self)
                loadSettings()
            } catch {
                let alert = UIAlertController(
                    title: L("settings.privacy_unavail"),
                    message: error.localizedDescription,
                    preferredStyle: .alert
                )
                alert.addAction(UIAlertAction(title: L("common.ok"), style: .default))
                present(alert, animated: true)
            }
        }
    }
    
    private func performResetOnboarding() {
        let alert = UIAlertController(title: L("settings.reset_title"), message: L("settings.reset_msg"), preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: L("settings.reset_btn"), style: .destructive, handler: { _ in
            UserDefaults.standard.set(false, forKey: "onboarding_completed")
            
            if let sceneDelegate = UIApplication.shared.connectedScenes.first?.delegate as? SceneDelegate,
               let window = sceneDelegate.window {
                UIView.transition(with: window, duration: 0.45, options: .transitionCrossDissolve, animations: {
                    window.rootViewController = Onboarding1VC()
                }, completion: nil)
            }
        }))
        alert.addAction(UIAlertAction(title: L("common.cancel"), style: .cancel))
        present(alert, animated: true)
    }
    
    private func showToast(message: String) {
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        present(alert, animated: true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            alert.dismiss(animated: true)
        }
    }
}

// MARK: - TableView delegates
extension SettingsViewController: UITableViewDelegate, UITableViewDataSource {
    
    func numberOfSections(in tableView: UITableView) -> Int {
        return sections.count
    }
    
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return sections[section].items.count
    }
    
    func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        return sections[section].title
    }
    
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let item = sections[indexPath.section].items[indexPath.row]
        
        if item.type == .darkMode {
            guard let cell = tableView.dequeueReusableCell(withIdentifier: "SettingsToggleCell", for: indexPath) as? SettingsToggleCell else {
                return UITableViewCell()
            }
            cell.configure(with: item)
            cell.onToggle = { [weak self] isDark in
                guard let self = self else { return }
                SettingsInterstitialManager.shared.showAdOnBack(from: self) {
                    UserDefaults.standard.set(isDark, forKey: "isDarkModeForced")
                    let style: UIUserInterfaceStyle = isDark ? .dark : .light
                    
                    if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene {
                        windowScene.windows.forEach { window in
                            UIView.transition(with: window, duration: 0.3, options: .transitionCrossDissolve, animations: {
                                window.overrideUserInterfaceStyle = style
                            }, completion: nil)
                        }
                    }
                }
            }
            return cell
        } else {
            guard let cell = tableView.dequeueReusableCell(withIdentifier: "SettingsCell", for: indexPath) as? SettingsCell else {
                return UITableViewCell()
            }
            cell.configure(with: item)
            return cell
        }
    }
    
    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let item = sections[indexPath.section].items[indexPath.row]
        
        switch item.type {
        case .currentPlan:
            break
        case .recentlyDeleted:
            showRecentlyDeletedGuide()
        case .darkMode:
            break
        case .language:
            showLanguageSelector()
        case .privacyPolicy:
            showWebLink(title: L("settings.item_privacy_policy"), urlString: "https://cleanifyai.blogspot.com/")
        case .privacyOptions:
            presentPrivacyOptions()
        case .rateApp:
            triggerRate()
        case .shareApp:
            triggerShare()
        case .resetOnboarding:
            break
        case .cleanupGuide:
            let vc = CleanUpGuideListViewController()
            vc.hidesBottomBarWhenPushed = true
            navigationController?.pushViewController(vc, animated: true)
        case .upgradePremium:
            if PremiumManager.shared.isPremium {
                let alert = UIAlertController(title: L("settings.premium_active_title"), message: L("settings.premium_active_msg"), preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: L("settings.awesome"), style: .default))
                present(alert, animated: true)
            } else {
                if #available(iOS 15.0, *) {
                    let paywallVC = PaywallViewController()
                    paywallVC.source = "settings_tab"
                    paywallVC.modalPresentationStyle = .fullScreen
                    present(paywallVC, animated: true)
                }
            }
        case .restorePurchases:
            if #available(iOS 15.0, *) {
                Task {
                    let success = await PremiumManager.shared.restorePurchases()
                    await MainActor.run {
                        if success {
                            let alert = UIAlertController(title: L("settings.restored_title"), message: L("settings.restored_msg"), preferredStyle: .alert)
                            alert.addAction(UIAlertAction(title: L("common.ok"), style: .default))
                            self.present(alert, animated: true)
                        } else {
                            let alert = UIAlertController(title: L("settings.restore_fail_title"), message: L("settings.restore_fail_msg"), preferredStyle: .alert)
                            alert.addAction(UIAlertAction(title: L("common.ok"), style: .default))
                            self.present(alert, animated: true)
                        }
                    }
                }
            }
        }
    }
    
    @objc private func premiumStatusChanged() {
        loadSettings()
    }
    
    @objc private func consentStatusChanged() {
        loadSettings()
    }
    
    @objc private func languageChanged() {
        titleLabel.text = L("settings.title")
        subtitleLabel.text = L("settings.subtitle")
        loadSettings()
    }
}

// MARK: - SettingsCell Standard Component
class SettingsCell: UITableViewCell {
    
    private let iconContainer = UIView()
    private let iconView = UIImageView()
    private let titleLabel = UILabel()
    private let detailLabel = UILabel()
    
    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        setupUI()
    }
    
    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }
    
    private func setupUI() {
        accessoryType = .disclosureIndicator
        
        iconContainer.layer.cornerRadius = 8
        iconContainer.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(iconContainer)
        
        iconView.contentMode = .scaleAspectFit
        iconView.tintColor = .white
        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconContainer.addSubview(iconView)
        
        titleLabel.font = .systemFont(ofSize: 16, weight: .semibold)
        titleLabel.textColor = .label
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(titleLabel)
        
        detailLabel.font = .systemFont(ofSize: 15, weight: .regular)
        detailLabel.textColor = .secondaryLabel
        detailLabel.textAlignment = .right
        detailLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(detailLabel)
        
        NSLayoutConstraint.activate([
            iconContainer.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            iconContainer.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            iconContainer.widthAnchor.constraint(equalToConstant: 30),
            iconContainer.heightAnchor.constraint(equalToConstant: 30),
            
            iconView.centerXAnchor.constraint(equalTo: iconContainer.centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: iconContainer.centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 16),
            iconView.heightAnchor.constraint(equalToConstant: 16),
            
            titleLabel.leadingAnchor.constraint(equalTo: iconContainer.trailingAnchor, constant: 16),
            titleLabel.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            
            detailLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            detailLabel.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            detailLabel.leadingAnchor.constraint(greaterThanOrEqualTo: titleLabel.trailingAnchor, constant: 8)
        ])
    }
    
    func configure(with item: SettingsViewController.SettingsItem) {
        titleLabel.text = item.title
        iconContainer.backgroundColor = item.iconColor
        iconView.image = UIImage(systemName: item.icon)
        
        if item.type == .resetOnboarding {
            titleLabel.textColor = .systemRed
        } else {
            titleLabel.textColor = .label
        }
        
        if item.type == .currentPlan {
            accessoryType = .none
            if PremiumManager.shared.isPremium {
                if let planID = PremiumManager.shared.activePlanID {
                    if planID.contains("weekly") {
                        detailLabel.text = L("settings.plan_weekly")
                    } else if planID.contains("monthly") {
                        detailLabel.text = L("settings.plan_monthly")
                    } else if planID.contains("yearly") {
                        detailLabel.text = L("settings.plan_yearly")
                    } else {
                        detailLabel.text = L("settings.plan_pro")
                    }
                } else {
                    detailLabel.text = L("settings.plan_pro")
                }
            } else {
                detailLabel.text = L("settings.plan_free")
            }
            detailLabel.isHidden = false
        } else if item.type == .language {
            accessoryType = .disclosureIndicator
            detailLabel.text = LocalizationManager.shared.currentLanguage.nativeName
            detailLabel.isHidden = false
        } else {
            accessoryType = .disclosureIndicator
            detailLabel.text = ""
            detailLabel.isHidden = true
        }
    }
}

// MARK: - SettingsToggleCell with Switch Override
class SettingsToggleCell: UITableViewCell {
    
    private let iconContainer = UIView()
    private let iconView = UIImageView()
    private let titleLabel = UILabel()
    private let toggleSwitch = UISwitch()
    
    var onToggle: ((Bool) -> Void)?
    
    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        setupUI()
    }
    
    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }
    
    private func setupUI() {
        selectionStyle = .none
        
        iconContainer.layer.cornerRadius = 8
        iconContainer.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(iconContainer)
        
        iconView.contentMode = .scaleAspectFit
        iconView.tintColor = .white
        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconContainer.addSubview(iconView)
        
        titleLabel.font = .systemFont(ofSize: 16, weight: .semibold)
        titleLabel.textColor = .label
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(titleLabel)
        
        toggleSwitch.addTarget(self, action: #selector(didToggle), for: .valueChanged)
        toggleSwitch.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(toggleSwitch)
        
        NSLayoutConstraint.activate([
            iconContainer.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            iconContainer.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            iconContainer.widthAnchor.constraint(equalToConstant: 30),
            iconContainer.heightAnchor.constraint(equalToConstant: 30),
            
            iconView.centerXAnchor.constraint(equalTo: iconContainer.centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: iconContainer.centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 16),
            iconView.heightAnchor.constraint(equalToConstant: 16),
            
            titleLabel.leadingAnchor.constraint(equalTo: iconContainer.trailingAnchor, constant: 16),
            titleLabel.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            
            toggleSwitch.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            toggleSwitch.centerYAnchor.constraint(equalTo: contentView.centerYAnchor)
        ])
    }
    
    func configure(with item: SettingsViewController.SettingsItem) {
        titleLabel.text = item.title
        iconContainer.backgroundColor = item.iconColor
        iconView.image = UIImage(systemName: item.icon)
        
        if item.type == .darkMode {
            if let isDark = UserDefaults.standard.object(forKey: "isDarkModeForced") as? Bool {
                toggleSwitch.isOn = isDark
            } else if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
                      let window = windowScene.windows.first {
                toggleSwitch.isOn = window.traitCollection.userInterfaceStyle == .dark
            }
        }
    }
    
    @objc private func didToggle() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        let isDark = toggleSwitch.isOn
        AnalyticsManager.shared.logThemeToggled(theme: isDark ? "Dark" : "Light")
        
        if let onToggle = onToggle {
            onToggle(isDark)
        } else {
            UserDefaults.standard.set(isDark, forKey: "isDarkModeForced")
            let style: UIUserInterfaceStyle = isDark ? .dark : .light
            
            if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene {
                windowScene.windows.forEach { window in
                    UIView.transition(with: window, duration: 0.3, options: .transitionCrossDissolve, animations: {
                        window.overrideUserInterfaceStyle = style
                    }, completion: nil)
                }
            }
        }
    }
}
