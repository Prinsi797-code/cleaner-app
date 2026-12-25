import UIKit
import Contacts
import FirebaseRemoteConfig
import GoogleMobileAds

class ContactCleanerViewController: UIViewController {
    
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let segmentControl = UISegmentedControl(items: [L("contacts.seg_names"), L("contacts.seg_numbers"), L("contacts.seg_incomplete")])
    private let emptyStateView = EmptyStateView()
    private let emptyNativeAdContainer = UIView()
    private var emptyNativeAdHeightConstraint: NSLayoutConstraint!
    private var emptyNativeAdHelper: SubNativeAdHelper?
    
    
    private let headerWrapper = UIView()
    private let headerCard = UIView()
    private let headerTitle = UILabel()
    private let totalCountLabel = UILabel()
    private let totalSizeLabel = UILabel()
    
    private var activeMode: Mode = .names
    private var cachedNativeAds: [IndexPath: NativeAd] = [:]
    private var failedAdIndexPaths = Set<IndexPath>()
    
    enum Mode {
        case names
        case numbers
        case incomplete
    }
    
    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        loadData()
        NotificationCenter.default.addObserver(self, selector: #selector(handlePremiumStatusChange), name: .premiumStatusChanged, object: nil)
    }
    
    deinit {
        NotificationCenter.default.removeObserver(self)
    }
    
    @objc private func handlePremiumStatusChange() {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            if PremiumManager.shared.isPremium {
                self.emptyNativeAdHelper?.collapse()
            }
            self.tableView.reloadData()
        }
    }
    
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        self.navigationController?.setNavigationBarHidden(true, animated: animated)
        loadData()
    }
    
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        tableView.contentInset.bottom = 60
        let duplicateCount = ContactScanManager.shared.duplicateNameGroups.count + ContactScanManager.shared.duplicatePhoneGroups.count
        let incompleteCount = ContactScanManager.shared.incompleteContactsList.count
        AnalyticsManager.shared.logContactsTabOpened(
            duplicateGroups: duplicateCount,
            incomplete: incompleteCount
        )
    }
    
    private func setupUI() {
        view.backgroundColor = .systemGroupedBackground
        
        // Custom Header Labels
        titleLabel.text = L("contacts.title")
        titleLabel.font = UIFont.roundedFont(ofSize: 32, weight: .bold)
        titleLabel.textColor = .label
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(titleLabel)
        
        subtitleLabel.text = L("contacts.subtitle")
        subtitleLabel.font = UIFont.roundedFont(ofSize: 15, weight: .medium)
        subtitleLabel.textColor = .secondaryLabel
        subtitleLabel.numberOfLines = 0
        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(subtitleLabel)
        
        
        let normalTextAttributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.roundedFont(ofSize: 14, weight: .medium)
        ]
        let selectedTextAttributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.roundedFont(ofSize: 14, weight: .bold)
        ]
        segmentControl.setTitleTextAttributes(normalTextAttributes, for: .normal)
        segmentControl.setTitleTextAttributes(selectedTextAttributes, for: .selected)
        
        segmentControl.selectedSegmentIndex = 0
        segmentControl.addTarget(self, action: #selector(didChangeSegment), for: .valueChanged)
        segmentControl.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(segmentControl)
        
        
        tableView.delegate = self
        tableView.dataSource = self
        tableView.register(ContactGroupCell.self, forCellReuseIdentifier: "GroupCell")
        tableView.register(IncompleteContactCell.self, forCellReuseIdentifier: "IncompleteCell")
        tableView.register(ContactNativeAdCell.self, forCellReuseIdentifier: "ContactAdCell")
        tableView.separatorStyle = .none
        tableView.backgroundColor = .clear
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)
        
        
        headerWrapper.frame = CGRect(x: 0, y: 0, width: view.bounds.width, height: 130)
        headerWrapper.backgroundColor = .clear
        
        headerCard.backgroundColor = .secondarySystemGroupedBackground
        headerCard.layer.cornerRadius = 16
        headerCard.translatesAutoresizingMaskIntoConstraints = false
        headerWrapper.addSubview(headerCard)
        
        let container = UIStackView()
        container.axis = .vertical
        container.spacing = 4
        container.alignment = .center
        container.translatesAutoresizingMaskIntoConstraints = false
        headerCard.addSubview(container)
        
        headerTitle.text = L("contacts.header_title")
        headerTitle.font = .systemFont(ofSize: 11, weight: .bold)
        headerTitle.textColor = .secondaryLabel
        container.addArrangedSubview(headerTitle)
        
        totalCountLabel.font = .systemFont(ofSize: 32, weight: .black)
        totalCountLabel.textColor = .systemBlue
        container.addArrangedSubview(totalCountLabel)
        
        totalSizeLabel.text = L("contacts.header_sub")
        totalSizeLabel.font = .systemFont(ofSize: 13, weight: .medium)
        totalSizeLabel.textColor = .secondaryLabel
        container.addArrangedSubview(totalSizeLabel)
        
        tableView.tableHeaderView = headerWrapper
        
        // Empty View setup
        emptyStateView.isHidden = true
        emptyStateView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(emptyStateView)
        
        // Empty-State Bottom Native Ad
        emptyNativeAdContainer.backgroundColor = .secondarySystemGroupedBackground
        emptyNativeAdContainer.layer.cornerRadius = 16
        emptyNativeAdContainer.layer.cornerCurve = .continuous
        emptyNativeAdContainer.clipsToBounds = true
        emptyNativeAdContainer.isHidden = true
        emptyNativeAdContainer.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(emptyNativeAdContainer)
        
        emptyNativeAdHeightConstraint = emptyNativeAdContainer.heightAnchor.constraint(equalToConstant: 0)
        
        let emptyCenterY = emptyStateView.centerYAnchor.constraint(equalTo: view.centerYAnchor, constant: -32)
        emptyCenterY.priority = .defaultHigh
        
        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            titleLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            
            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 8),
            subtitleLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            subtitleLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
            
            segmentControl.topAnchor.constraint(equalTo: subtitleLabel.bottomAnchor, constant: 24),
            segmentControl.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            segmentControl.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            segmentControl.heightAnchor.constraint(equalToConstant: 45),

            tableView.topAnchor.constraint(equalTo: segmentControl.bottomAnchor, constant: 16),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            
            headerCard.topAnchor.constraint(equalTo: headerWrapper.topAnchor, constant: 0),
            headerCard.bottomAnchor.constraint(equalTo: headerWrapper.bottomAnchor, constant: -20),
            headerCard.leadingAnchor.constraint(equalTo: headerWrapper.leadingAnchor, constant: 20),
            headerCard.trailingAnchor.constraint(equalTo: headerWrapper.trailingAnchor, constant: -20),
            
            container.centerXAnchor.constraint(equalTo: headerCard.centerXAnchor),
            container.centerYAnchor.constraint(equalTo: headerCard.centerYAnchor),
            
            emptyStateView.topAnchor.constraint(greaterThanOrEqualTo: segmentControl.bottomAnchor, constant: 16),
            emptyStateView.bottomAnchor.constraint(lessThanOrEqualTo: emptyNativeAdContainer.topAnchor, constant: -12),
            emptyStateView.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyCenterY,
            emptyStateView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            emptyStateView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            
            emptyNativeAdContainer.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            emptyNativeAdContainer.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            emptyNativeAdContainer.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -12),
            emptyNativeAdHeightConstraint
        ])
    }
    
    private func loadEmptyStateNativeAdIfNeeded() {
        guard !PremiumManager.shared.isPremium, GoogleMobileAdsConsentManager.shared.canRequestAds else {
            emptyNativeAdHelper?.collapse()
            return
        }
        if emptyNativeAdHelper == nil {
            let isSmall = UIScreen.main.bounds.height < 740
            emptyNativeAdHelper = SubNativeAdHelper(
                containerView: emptyNativeAdContainer,
                viewController: self,
                heightConstraint: emptyNativeAdHeightConstraint,
                toggleKey: "sub_native_show",
                placementIdKey: "sub_native_id",
                analyticsPlacement: "contacts_empty",
                requestKey: "contacts_empty_native",
                defaultCardHeight: isSmall ? 72 : 180,
                compactMode: isSmall,
                useBannerView: isSmall
            )
            emptyNativeAdHelper?.onAdLoaded = { [weak self] _ in
                UIView.animate(withDuration: 0.25) {
                    self?.view.layoutIfNeeded()
                }
            }
        }
        emptyNativeAdHelper?.fetchRemoteConfigAndLoadNativeAd(allowPreloaded: true)
    }
    
    private func loadData() {
        let contactsStatus = CNContactStore.authorizationStatus(for: .contacts)
        guard contactsStatus == .authorized else {
            emptyStateView.configure(
                iconName: "person.crop.circle.badge.exclamationmark",
                title: L("contacts.perm_title"),
                subtitle: L("contacts.perm_sub"),
                iconColor: .systemOrange,
                buttonTitle: L("contacts.open_settings"),
                buttonColor: .systemBlue
            ) {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            emptyStateView.isHidden = false
            tableView.isHidden = true
            loadEmptyStateNativeAdIfNeeded()
            return
        }
        
        let totalCleanable = ContactScanManager.shared.duplicateNameGroups.count +
                             ContactScanManager.shared.duplicatePhoneGroups.count +
                             ContactScanManager.shared.incompleteContactsList.count
        totalCountLabel.text = LF("contacts.dup_count", totalCleanable)
        if totalCleanable > 0 && AdManager.shared.isToggleEnabled("common_inter_show") {
            SettingsInterstitialManager.shared.preloadInterstitialAd()
        }
        
        let hasData: Bool
        switch activeMode {
        case .names:
            hasData = !ContactScanManager.shared.duplicateNameGroups.isEmpty
            emptyStateView.configure(iconName: "person.2.slash.fill", title: L("contacts.empty_names_title"), subtitle: L("contacts.empty_names_sub"), iconColor: .systemPurple)
        case .numbers:
            hasData = !ContactScanManager.shared.duplicatePhoneGroups.isEmpty
            emptyStateView.configure(iconName: "phone.badge.checkmark", title: L("contacts.empty_nums_title"), subtitle: L("contacts.empty_nums_sub"), iconColor: .systemBlue)
        case .incomplete:
            hasData = !ContactScanManager.shared.incompleteContactsList.isEmpty
            emptyStateView.configure(iconName: "person.badge.shield.checkmark.fill", title: L("contacts.empty_inc_title"), subtitle: L("contacts.empty_inc_sub"), iconColor: .systemGreen)
        }
        
        emptyStateView.isHidden = hasData
        tableView.isHidden = !hasData
        if hasData {
            emptyNativeAdHelper?.collapse()
        } else {
            loadEmptyStateNativeAdIfNeeded()
        }
        tableView.reloadData()
    }
    
    @objc private func didChangeSegment() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        let segTitle: String
        switch segmentControl.selectedSegmentIndex {
        case 0:
            activeMode = .names
            segTitle = "Duplicate Names"
        case 1:
            activeMode = .numbers
            segTitle = "Duplicate Numbers"
        case 2:
            activeMode = .incomplete
            segTitle = "Incomplete"
        default:
            segTitle = "Other"
        }
        AnalyticsManager.shared.logContactsSegmentChanged(segment: segTitle)
        cachedNativeAds.removeAll()
        failedAdIndexPaths.removeAll()
        loadData()
    }
    
    // MARK: - Action Handlers
    private func mergeGroup(_ group: ContactGroup, skipInterstitial: Bool = false) {
        let store = CNContactStore()
        let saveRequest = CNSaveRequest()
        
        guard let primaryContact = group.contacts.first?.mutableCopy() as? CNMutableContact else { return }
        
        var mergedPhones = primaryContact.phoneNumbers
        var mergedEmails = primaryContact.emailAddresses
        
        for index in 1..<group.contacts.count {
            let duplicate = group.contacts[index]
            
            for phone in duplicate.phoneNumbers {
                if !mergedPhones.contains(where: { $0.value.stringValue == phone.value.stringValue }) {
                    mergedPhones.append(phone)
                }
            }
            
            for email in duplicate.emailAddresses {
                if !mergedEmails.contains(where: { $0.value as String == email.value as String }) {
                    mergedEmails.append(email)
                }
            }
            
            if let mutableDuplicate = duplicate.mutableCopy() as? CNMutableContact {
                saveRequest.delete(mutableDuplicate)
            }
        }
        
        primaryContact.phoneNumbers = mergedPhones
        primaryContact.emailAddresses = mergedEmails
        saveRequest.update(primaryContact)
        
        do {
            try store.execute(saveRequest)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            AnalyticsManager.shared.logContactsMerged(count: group.contacts.count)
            let successVC = CleanupSuccessViewController(
                kind: .contacts,
                itemCount: group.contacts.count,
                freedBytes: 0,
                onDone: { [weak self] in
                    guard let self = self, !skipInterstitial else { return }
                    SettingsInterstitialManager.shared.showAdOnBack(from: self, placement: "contact_merge", cooldownSeconds: 15.0) {}
                }
            )
            present(successVC, animated: true)
            
            ContactScanManager.shared.scanContacts(progressHandler: { _, _ in }, completion: { [weak self] in
                self?.loadData()
            })
        } catch {
            print("Error executing contact merge save: \(error)")
        }
    }
    
    private func deleteIncompleteContact(_ contact: CNContact) {
        let store = CNContactStore()
        let saveRequest = CNSaveRequest()
        
        guard let mutable = contact.mutableCopy() as? CNMutableContact else { return }
        saveRequest.delete(mutable)
        
        do {
            try store.execute(saveRequest)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            AnalyticsManager.shared.logIncompleteContactDeleted()
            let successVC = CleanupSuccessViewController(
                kind: .contacts,
                itemCount: 1,
                freedBytes: 0,
                onDone: { [weak self] in
                    guard let self = self else { return }
                    SettingsInterstitialManager.shared.showAdOnBack(from: self, placement: "contact_delete", cooldownSeconds: 15.0) {}
                }
            )
            present(successVC, animated: true)
            
            ContactScanManager.shared.scanContacts(progressHandler: { _, _ in }, completion: { [weak self] in
                self?.loadData()
            })
        } catch {
            print("Error deleting incomplete contact: \(error)")
        }
    }
    
    private func showToast(message: String, completion: (() -> Void)? = nil) {
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        present(alert, animated: true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            alert.dismiss(animated: true) {
                completion?()
            }
        }
    }
}

// MARK: - TableView delegates
extension ContactCleanerViewController: UITableViewDelegate, UITableViewDataSource {
    
    private var isNativeAdEnabled: Bool {
        if PremiumManager.shared.isPremium || !GoogleMobileAdsConsentManager.shared.canRequestAds { return false }
        let remoteConfig = RemoteConfig.remoteConfig()
        let show = remoteConfig.configValue(forKey: "sub_native_show").boolValue
        let adID = (remoteConfig.configValue(forKey: "sub_native_id").stringValue ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return show && !adID.isEmpty && adID != "(empty string)" && (adID.contains("ca-app-pub-") || adID.contains("/"))
    }
    
    private var currentContactCount: Int {
        switch activeMode {
        case .names: return ContactScanManager.shared.duplicateNameGroups.count
        case .numbers: return ContactScanManager.shared.duplicatePhoneGroups.count
        case .incomplete: return ContactScanManager.shared.incompleteContactsList.count
        }
    }
    
    private func isAdRow(_ row: Int, contactCount: Int) -> Bool {
        guard isNativeAdEnabled, contactCount > 0 else { return false }
        if contactCount <= 2 {
            return row == contactCount
        }
        return row >= 2 && (row - 2) % 7 == 0
    }
    
    private func contactIndex(for row: Int, contactCount: Int) -> Int {
        guard isNativeAdEnabled, contactCount > 0 else { return row }
        if contactCount <= 2 {
            return row
        }
        if row < 2 {
            return row
        }
        let adsBefore = ((row - 2) / 7) + 1
        return row - adsBefore
    }
    
    private func totalRows(for contactCount: Int) -> Int {
        guard isNativeAdEnabled, contactCount > 0 else { return contactCount }
        if contactCount <= 2 {
            return contactCount + 1
        }
        let adCount = 1 + ((contactCount - 3) / 6)
        return contactCount + adCount
    }
    
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return totalRows(for: currentContactCount)
    }
    
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let count = currentContactCount
        if isAdRow(indexPath.row, contactCount: count) {
            guard let cell = tableView.dequeueReusableCell(withIdentifier: "ContactAdCell", for: indexPath) as? ContactNativeAdCell else {
                return UITableViewCell()
            }
            cell.configure(
                viewController: self,
                indexPath: indexPath,
                cachedAd: cachedNativeAds[indexPath],
                analyticsPlacement: "contacts_list",
                onAdLoaded: { [weak self] loadedAd in
                    guard let self = self else { return }
                    self.cachedNativeAds[indexPath] = loadedAd
                    if self.failedAdIndexPaths.remove(indexPath) != nil {
                        self.tableView.beginUpdates()
                        self.tableView.endUpdates()
                    }
                },
                onAdFailed: { [weak self] in
                    guard let self = self else { return }
                    if self.failedAdIndexPaths.insert(indexPath).inserted {
                        self.tableView.beginUpdates()
                        self.tableView.endUpdates()
                    }
                }
            )
            return cell
        }
        
        let itemIndex = contactIndex(for: indexPath.row, contactCount: count)
        switch activeMode {
        case .names:
            guard let cell = tableView.dequeueReusableCell(withIdentifier: "GroupCell", for: indexPath) as? ContactGroupCell else {
                return UITableViewCell()
            }
            let group = ContactScanManager.shared.duplicateNameGroups[itemIndex]
            cell.configure(title: group.key, count: group.contacts.count, iconName: "person.2.fill")
            return cell
            
        case .numbers:
            guard let cell = tableView.dequeueReusableCell(withIdentifier: "GroupCell", for: indexPath) as? ContactGroupCell else {
                return UITableViewCell()
            }
            let group = ContactScanManager.shared.duplicatePhoneGroups[itemIndex]
            cell.configure(title: group.key, count: group.contacts.count, iconName: "phone.fill")
            return cell
            
        case .incomplete:
            guard let cell = tableView.dequeueReusableCell(withIdentifier: "IncompleteCell", for: indexPath) as? IncompleteContactCell else {
                return UITableViewCell()
            }
            let contact = ContactScanManager.shared.incompleteContactsList[itemIndex]
            let fullName = "\(contact.givenName) \(contact.familyName)".trimmingCharacters(in: .whitespacesAndNewlines)
            
            if fullName.isEmpty {
                cell.configure(title: L("contacts.no_name"), subtitle: L("contacts.inc_profile"))
            } else {
                cell.configure(title: fullName, subtitle: L("contacts.missing_details"))
            }
            return cell
        }
    }
    
    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        if isAdRow(indexPath.row, contactCount: currentContactCount) {
            return failedAdIndexPaths.contains(indexPath) ? 0.1 : UITableView.automaticDimension
        }
        return UITableView.automaticDimension
    }
    
    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        
        let count = currentContactCount
        if isAdRow(indexPath.row, contactCount: count) {
            return
        }
        
        let itemIndex = contactIndex(for: indexPath.row, contactCount: count)
        switch activeMode {
        case .names:
            let group = ContactScanManager.shared.duplicateNameGroups[itemIndex]
            promptMerge(for: group)
        case .numbers:
            let group = ContactScanManager.shared.duplicatePhoneGroups[itemIndex]
            promptMerge(for: group)
        case .incomplete:
            let contact = ContactScanManager.shared.incompleteContactsList[itemIndex]
            promptDelete(for: contact)
        }
    }
    
    private func promptMerge(for group: ContactGroup) {
        if !PremiumManager.shared.isPremium && RewardedAdManager.shared.isAdRequired() {
            let promptVC = SmartScanPromptViewController(
                title: L("contacts.merge_sheet_title"),
                message: LF("contacts.merge_sheet_msg", group.contacts.count),
                watchTitle: L("contacts.merge_sheet_watch"),
                watchSubtitle: L("contacts.merge_sheet_watch_sub"),
                proSubtitle: L("contacts.merge_sheet_pro_sub"),
                iconSystemName: "person.2.fill",
                onWatchAd: { [weak self] in
                    guard let self = self else { return }
                    RewardedAdManager.shared.presentWithLoadingIfNeeded(from: self, rewardType: "contact_merge") { success in
                        if success {
                            let previewVC = MergePreviewViewController(group: group) { [weak self] in
                                self?.mergeGroup(group, skipInterstitial: true)
                            }
                            self.present(previewVC, animated: true)
                        } else {
                            let failAlert = UIAlertController(
                                title: L("common.ad_not_ready"),
                                message: L("common.ad_not_ready_retry"),
                                preferredStyle: .alert
                            )
                            failAlert.addAction(UIAlertAction(title: L("common.ok"), style: .default))
                            self.present(failAlert, animated: true)
                        }
                    }
                },
                onUpgradePremium: { [weak self] in
                    if #available(iOS 15.0, *) {
                        let paywallVC = PaywallViewController()
                        paywallVC.source = "contact_merge"
                        paywallVC.modalPresentationStyle = .fullScreen
                        self?.present(paywallVC, animated: true)
                    }
                }
            )
            present(promptVC, animated: false)
            return
        }
        
        let previewVC = MergePreviewViewController(group: group) { [weak self] in
            self?.mergeGroup(group, skipInterstitial: false)
        }
        present(previewVC, animated: true)
    }
    
    private func promptDelete(for contact: CNContact) {
        let alert = UIAlertController(title: L("contacts.delete_prompt_title"), message: L("contacts.delete_prompt_msg"), preferredStyle: .actionSheet)
        alert.addAction(UIAlertAction(title: L("contacts.delete_action"), style: .destructive, handler: { [weak self] _ in
            self?.deleteIncompleteContact(contact)
        }))
        alert.addAction(UIAlertAction(title: L("common.cancel"), style: .cancel))
        present(alert, animated: true)
    }
}

// MARK: - ContactGroupCell custom Cell
class ContactGroupCell: UITableViewCell {
    
    private let cardView = UIView()
    private let iconImageView = UIImageView()
    private let titleLabel = UILabel()
    private let countLabel = UILabel()
    private let chevronImageView = UIImageView()
    
    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        setupUI()
    }
    
    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }
    
    private func setupUI() {
        selectionStyle = .none
        backgroundColor = .clear
        
        cardView.backgroundColor = .secondarySystemGroupedBackground
        cardView.layer.cornerRadius = 16
        cardView.layer.shadowColor = UIColor.black.cgColor
        cardView.layer.shadowOpacity = 0.05
        cardView.layer.shadowOffset = CGSize(width: 0, height: 4)
        cardView.layer.shadowRadius = 8
        cardView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(cardView)
        
        iconImageView.tintColor = .systemBlue
        iconImageView.contentMode = .scaleAspectFit
        iconImageView.translatesAutoresizingMaskIntoConstraints = false
        cardView.addSubview(iconImageView)
        
        titleLabel.font = UIFont.roundedFont(ofSize: 17, weight: .semibold)
        titleLabel.textColor = .label
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        cardView.addSubview(titleLabel)
        
        countLabel.textColor = .white
        countLabel.font = UIFont.roundedFont(ofSize: 13, weight: .bold)
        countLabel.backgroundColor = .systemBlue
        countLabel.layer.cornerRadius = 14
        countLabel.clipsToBounds = true
        countLabel.textAlignment = .center
        countLabel.translatesAutoresizingMaskIntoConstraints = false
        cardView.addSubview(countLabel)
        
        chevronImageView.image = UIImage(systemName: "chevron.right")
        chevronImageView.tintColor = .tertiaryLabel
        chevronImageView.contentMode = .scaleAspectFit
        chevronImageView.translatesAutoresizingMaskIntoConstraints = false
        cardView.addSubview(chevronImageView)
        
        NSLayoutConstraint.activate([
            cardView.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 8),
            cardView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -8),
            cardView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 20),
            cardView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -20),
            cardView.heightAnchor.constraint(greaterThanOrEqualToConstant: 64),
            
            iconImageView.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: 16),
            iconImageView.centerYAnchor.constraint(equalTo: cardView.centerYAnchor),
            iconImageView.widthAnchor.constraint(equalToConstant: 24),
            iconImageView.heightAnchor.constraint(equalToConstant: 24),
            
            titleLabel.leadingAnchor.constraint(equalTo: iconImageView.trailingAnchor, constant: 16),
            titleLabel.centerYAnchor.constraint(equalTo: cardView.centerYAnchor),
            titleLabel.trailingAnchor.constraint(equalTo: countLabel.leadingAnchor, constant: -12),
            
            chevronImageView.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -16),
            chevronImageView.centerYAnchor.constraint(equalTo: cardView.centerYAnchor),
            chevronImageView.widthAnchor.constraint(equalToConstant: 12),
            chevronImageView.heightAnchor.constraint(equalToConstant: 20),
            
            countLabel.trailingAnchor.constraint(equalTo: chevronImageView.leadingAnchor, constant: -12),
            countLabel.centerYAnchor.constraint(equalTo: cardView.centerYAnchor),
            countLabel.widthAnchor.constraint(equalToConstant: 28),
            countLabel.heightAnchor.constraint(equalToConstant: 28)
        ])
    }
    
    func configure(title: String, count: Int, iconName: String) {
        titleLabel.text = title
        countLabel.text = "\(count)"
        iconImageView.image = UIImage(systemName: iconName)
    }
    
    override func setHighlighted(_ highlighted: Bool, animated: Bool) {
        super.setHighlighted(highlighted, animated: animated)
        UIView.animate(withDuration: 0.1) {
            self.cardView.transform = highlighted ? CGAffineTransform(scaleX: 0.98, y: 0.98) : .identity
            self.cardView.alpha = highlighted ? 0.8 : 1.0
        }
    }
}

// MARK: - IncompleteContactCell custom Cell
class IncompleteContactCell: UITableViewCell {
    
    private let cardView = UIView()
    private let iconImageView = UIImageView()
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let chevronImageView = UIImageView()
    
    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        setupUI()
    }
    
    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }
    
    private func setupUI() {
        selectionStyle = .none
        backgroundColor = .clear
        
        cardView.backgroundColor = .secondarySystemGroupedBackground
        cardView.layer.cornerRadius = 16
        cardView.layer.shadowColor = UIColor.black.cgColor
        cardView.layer.shadowOpacity = 0.05
        cardView.layer.shadowOffset = CGSize(width: 0, height: 4)
        cardView.layer.shadowRadius = 8
        cardView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(cardView)
        
        iconImageView.image = UIImage(systemName: "person.crop.circle.badge.exclamationmark")
        iconImageView.tintColor = .systemRed
        iconImageView.contentMode = .scaleAspectFit
        iconImageView.translatesAutoresizingMaskIntoConstraints = false
        cardView.addSubview(iconImageView)
        
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 2
        stack.translatesAutoresizingMaskIntoConstraints = false
        cardView.addSubview(stack)
        
        titleLabel.font = UIFont.roundedFont(ofSize: 17, weight: .semibold)
        titleLabel.textColor = .label
        stack.addArrangedSubview(titleLabel)
        
        subtitleLabel.font = UIFont.roundedFont(ofSize: 14, weight: .medium)
        subtitleLabel.textColor = .secondaryLabel
        stack.addArrangedSubview(subtitleLabel)
        
        chevronImageView.image = UIImage(systemName: "chevron.right")
        chevronImageView.tintColor = .tertiaryLabel
        chevronImageView.contentMode = .scaleAspectFit
        chevronImageView.translatesAutoresizingMaskIntoConstraints = false
        cardView.addSubview(chevronImageView)
        
        NSLayoutConstraint.activate([
            cardView.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 8),
            cardView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -8),
            cardView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 20),
            cardView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -20),
            cardView.heightAnchor.constraint(greaterThanOrEqualToConstant: 72),
            
            iconImageView.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: 16),
            iconImageView.centerYAnchor.constraint(equalTo: cardView.centerYAnchor),
            iconImageView.widthAnchor.constraint(equalToConstant: 28),
            iconImageView.heightAnchor.constraint(equalToConstant: 28),
            
            stack.leadingAnchor.constraint(equalTo: iconImageView.trailingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: chevronImageView.leadingAnchor, constant: -12),
            stack.centerYAnchor.constraint(equalTo: cardView.centerYAnchor),
            
            chevronImageView.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -16),
            chevronImageView.centerYAnchor.constraint(equalTo: cardView.centerYAnchor),
            chevronImageView.widthAnchor.constraint(equalToConstant: 12),
            chevronImageView.heightAnchor.constraint(equalToConstant: 20)
        ])
    }
    
    func configure(title: String, subtitle: String) {
        titleLabel.text = title
        subtitleLabel.text = subtitle
    }
    
    override func setHighlighted(_ highlighted: Bool, animated: Bool) {
        super.setHighlighted(highlighted, animated: animated)
        UIView.animate(withDuration: 0.1) {
            self.cardView.transform = highlighted ? CGAffineTransform(scaleX: 0.98, y: 0.98) : .identity
            self.cardView.alpha = highlighted ? 0.8 : 1.0
        }
    }
}

// MARK: - Inline Native Ad Cell
class ContactNativeAdCell: UITableViewCell {
    
    private let adContainer = UIView()
    private var heightConstraint: NSLayoutConstraint!
    private var nativeAdHelper: SubNativeAdHelper?
    private var currentIndexPath: IndexPath?
    
    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        setupUI()
    }
    
    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupUI()
    }
    
    private func setupUI() {
        selectionStyle = .none
        backgroundColor = .clear
        contentView.backgroundColor = .clear
        
        adContainer.backgroundColor = .secondarySystemGroupedBackground
        adContainer.layer.cornerRadius = 16
        adContainer.clipsToBounds = true
        adContainer.translatesAutoresizingMaskIntoConstraints = false
        
        let shadowWrapper = UIView()
        shadowWrapper.backgroundColor = .clear
        shadowWrapper.layer.shadowColor = UIColor.black.cgColor
        shadowWrapper.layer.shadowOpacity = 0.05
        shadowWrapper.layer.shadowOffset = CGSize(width: 0, height: 4)
        shadowWrapper.layer.shadowRadius = 8
        shadowWrapper.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(shadowWrapper)
        shadowWrapper.addSubview(adContainer)
        
        heightConstraint = adContainer.heightAnchor.constraint(equalToConstant: 72)
        heightConstraint.priority = .defaultHigh
        
        NSLayoutConstraint.activate([
            shadowWrapper.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 8),
            shadowWrapper.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -8),
            shadowWrapper.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 20),
            shadowWrapper.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -20),
            
            adContainer.topAnchor.constraint(equalTo: shadowWrapper.topAnchor),
            adContainer.bottomAnchor.constraint(equalTo: shadowWrapper.bottomAnchor),
            adContainer.leadingAnchor.constraint(equalTo: shadowWrapper.leadingAnchor),
            adContainer.trailingAnchor.constraint(equalTo: shadowWrapper.trailingAnchor),
            heightConstraint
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
        let sameRow = currentIndexPath == indexPath
        currentIndexPath = indexPath
        
        if nativeAdHelper == nil {
            nativeAdHelper = SubNativeAdHelper(
                containerView: adContainer,
                viewController: viewController,
                heightConstraint: heightConstraint,
                toggleKey: "sub_native_show",
                placementIdKey: "sub_native_id",
                analyticsPlacement: analyticsPlacement,
                defaultCardHeight: 72,
                compactMode: true,
                useBannerView: true
            )
        }
        
        nativeAdHelper?.onAdLoaded = onAdLoaded
        nativeAdHelper?.onAdFailed = onAdFailed
        
        if let cachedAd = cachedAd {
            if !sameRow || adContainer.subviews.isEmpty {
                nativeAdHelper?.displayCachedAd(cachedAd)
            }
            return
        }
        
        nativeAdHelper?.loadUsingCachedRemoteConfig(allowPreloaded: true)
    }
}
