//
//  PhotoCleanerViewController.swift
//  Cleanify
//
//  Created by Aniket Dhandhukiya on 14/07/26.
//

import UIKit
import Photos

class PhotoCleanerViewController: UIViewController, RecentlyDeletedCardDelegate {
    
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let tableView = UITableView(frame: .zero, style: .insetGrouped)
    private let headerWrapper = UIView()
    private let headerCard = UIView()
    private let totalCountLabel = UILabel()
    private let totalSizeLabel = UILabel()
    
    private var categories: [PhotoCategory] = []
    
    struct PhotoCategory {
        let title: String
        let analyticsName: String
        let icon: String
        let iconColor: UIColor
        let count: Int
        let type: CategoryType
        
        enum CategoryType {
            case duplicates
            case similar
            case screenshots
            case livePhotos
            case bursts
            case blurry
            case all
        }
    }
    
    private var recentlyDeletedCard: RecentlyDeletedCardView?
    private let nativeAdContainer = UIView()
    private var nativeAdHeightConstraint: NSLayoutConstraint!
    private var nativeAdHelper: SubNativeAdHelper?
    
    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        loadData()
        setupNativeAd()
        NotificationCenter.default.addObserver(self, selector: #selector(handlePremiumStatusChange), name: .premiumStatusChanged, object: nil)
    }
    
    deinit {
        NotificationCenter.default.removeObserver(self)
    }
    
    @objc private func handlePremiumStatusChange() {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            if PremiumManager.shared.isPremium {
                self.nativeAdHelper?.collapse()
                self.updateHeaderLayout(adHeight: 0)
            }
        }
    }
    
    private func setupNativeAd() {
        nativeAdHelper = SubNativeAdHelper(
            containerView: nativeAdContainer,
            viewController: self,
            heightConstraint: nativeAdHeightConstraint,
            toggleKey: "sub_native_show",
            placementIdKey: "sub_native_id",
            analyticsPlacement: "photos_home",
            defaultCardHeight: 72,
            compactMode: true,
            useBannerView: true
        )
        nativeAdHelper?.onAdLoaded = { [weak self] _ in
            self?.updateHeaderLayout(adHeight: 72)
        }
        nativeAdHelper?.onAdFailed = { [weak self] in
            self?.updateHeaderLayout(adHeight: 0)
        }
        nativeAdHelper?.loadUsingCachedRemoteConfig(allowPreloaded: true)
    }
    
    private func updateHeaderLayout(adHeight: CGFloat) {
        let cardHeight: CGFloat = 110
        let adSpacing: CGFloat = 16
        let newHeight: CGFloat = adHeight > 0 ? (cardHeight + adSpacing + adHeight) : cardHeight
        guard abs(headerWrapper.frame.height - newHeight) > 1 else { return }
        headerWrapper.frame.size.height = newHeight
        tableView.tableHeaderView = headerWrapper
    }
    
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        
        self.navigationController?.setNavigationBarHidden(true, animated: animated)
        loadData()
    }
    
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        tableView.contentInset.bottom = 60
    }
    
    private func setupUI() {
        view.backgroundColor = .systemGroupedBackground
        
        // Custom Header Labels (replacing navigation title)
        titleLabel.text = L("photos.title")
        titleLabel.font = UIFont.roundedFont(ofSize: 32, weight: .bold)
        titleLabel.textColor = .label
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(titleLabel)
        
        subtitleLabel.text = L("photos.subtitle")
        subtitleLabel.font = UIFont.roundedFont(ofSize: 15, weight: .medium)
        subtitleLabel.textColor = .secondaryLabel
        subtitleLabel.numberOfLines = 0
        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(subtitleLabel)
        
        // Setup table view
        tableView.delegate = self
        tableView.dataSource = self
        tableView.register(PhotoCategoryCell.self, forCellReuseIdentifier: "CategoryCell")
        tableView.showsVerticalScrollIndicator = false
        if #available(iOS 15.0, *) {
            tableView.sectionHeaderTopPadding = 0
        }
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)
        
        // Dynamic stats card as header
        headerWrapper.frame = CGRect(x: 0, y: 0, width: view.bounds.width, height: 110)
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
        
        let headerTitle = UILabel()
        headerTitle.text = L("photos.header_title")
        headerTitle.font = .systemFont(ofSize: 11, weight: .bold)
        headerTitle.textColor = .secondaryLabel
        container.addArrangedSubview(headerTitle)
        
        totalCountLabel.font = .systemFont(ofSize: 32, weight: .black)
        totalCountLabel.textColor = .systemGreen
        container.addArrangedSubview(totalCountLabel)
        
        totalSizeLabel.text = L("photos.header_sub")
        totalSizeLabel.font = .systemFont(ofSize: 13, weight: .medium)
        totalSizeLabel.textColor = .secondaryLabel
        container.addArrangedSubview(totalSizeLabel)
        
        nativeAdContainer.backgroundColor = .secondarySystemGroupedBackground
        nativeAdContainer.layer.cornerRadius = 16
        nativeAdContainer.clipsToBounds = true
        nativeAdContainer.isHidden = true
        nativeAdContainer.translatesAutoresizingMaskIntoConstraints = false
        headerWrapper.addSubview(nativeAdContainer)
        
        nativeAdHeightConstraint = nativeAdContainer.heightAnchor.constraint(equalToConstant: 0)
        
        tableView.tableHeaderView = headerWrapper
        
        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            titleLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            
            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 8),
            subtitleLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            subtitleLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
            
            tableView.topAnchor.constraint(equalTo: subtitleLabel.bottomAnchor, constant: 24),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            
            headerCard.topAnchor.constraint(equalTo: headerWrapper.topAnchor, constant: 0),
            headerCard.heightAnchor.constraint(equalToConstant: 110),
            headerCard.leadingAnchor.constraint(equalTo: headerWrapper.leadingAnchor, constant: 20),
            headerCard.trailingAnchor.constraint(equalTo: headerWrapper.trailingAnchor, constant: -20),
            
            nativeAdContainer.topAnchor.constraint(equalTo: headerCard.bottomAnchor, constant: 16),
            nativeAdContainer.leadingAnchor.constraint(equalTo: headerWrapper.leadingAnchor, constant: 20),
            nativeAdContainer.trailingAnchor.constraint(equalTo: headerWrapper.trailingAnchor, constant: -20),
            nativeAdHeightConstraint,
            
            container.centerXAnchor.constraint(equalTo: headerCard.centerXAnchor),
            container.centerYAnchor.constraint(equalTo: headerCard.centerYAnchor)
        ])
        
        // Setup Recently Deleted Card
        recentlyDeletedCard = RecentlyDeletedCardView()
        recentlyDeletedCard?.delegate = self
        
        let footerContainer = UIView(frame: CGRect(x: 0, y: 0, width: view.bounds.width, height: 360))
        recentlyDeletedCard?.translatesAutoresizingMaskIntoConstraints = false
        if let card = recentlyDeletedCard {
            footerContainer.addSubview(card)
            NSLayoutConstraint.activate([
                card.topAnchor.constraint(equalTo: footerContainer.topAnchor, constant: 16),
                card.leadingAnchor.constraint(equalTo: footerContainer.leadingAnchor, constant: 20),
                card.trailingAnchor.constraint(equalTo: footerContainer.trailingAnchor, constant: -20),
                card.bottomAnchor.constraint(equalTo: footerContainer.bottomAnchor, constant: -16)
            ])
        }
        
        tableView.tableFooterView = footerContainer
    }
    
    private func loadData() {
        let duplicatesCount = PhotoScanManager.shared.duplicateGroups.flatMap({ $0.assets }).count
        let similarCount = PhotoScanManager.shared.similarGroups.flatMap({ $0.assets }).count
        let screenshotsCount = PhotoScanManager.shared.screenshots.count
        let liveCount = PhotoScanManager.shared.livePhotos.count
        let burstsCount = PhotoScanManager.shared.burstPhotos.count
        let blurryCount = PhotoScanManager.shared.blurryPhotos.count
        let allCount = PhotoScanManager.shared.allPhotos.count
        
        categories = [
            PhotoCategory(title: L("photos.cat_duplicates"), analyticsName: "Duplicate Photos", icon: "square.on.square.fill", iconColor: .systemPurple, count: duplicatesCount, type: .duplicates),
            PhotoCategory(title: L("photos.cat_similar"), analyticsName: "Similar Photos", icon: "photo.stack.fill", iconColor: .systemBlue, count: similarCount, type: .similar),
            PhotoCategory(title: L("photos.cat_screenshots"), analyticsName: "Screenshots", icon: "iphone.circle.fill", iconColor: .systemOrange, count: screenshotsCount, type: .screenshots),
            PhotoCategory(title: L("photos.cat_live"), analyticsName: "Live Photos", icon: "livephoto", iconColor: .systemGreen, count: liveCount, type: .livePhotos),
            PhotoCategory(title: L("photos.cat_bursts"), analyticsName: "Burst Photos", icon: "burst.fill", iconColor: .systemTeal, count: burstsCount, type: .bursts),
            PhotoCategory(title: L("photos.cat_blurry"), analyticsName: "Blurry Photos", icon: "drop.circle.fill", iconColor: .systemIndigo, count: blurryCount, type: .blurry),
            PhotoCategory(title: L("photos.cat_all"), analyticsName: "All Photos", icon: "photo", iconColor: .systemGray, count: allCount, type: .all)
        ]
        
        let totalCleanable = duplicatesCount + similarCount + screenshotsCount + burstsCount + blurryCount
        totalCountLabel.text = LF("photos.items_count", totalCleanable)
        
        tableView.reloadData()
    }
}

// MARK: - UITableView Delegates
extension PhotoCleanerViewController: UITableViewDelegate, UITableViewDataSource {
    
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return categories.count
    }
    
    func tableView(_ tableView: UITableView, heightForHeaderInSection section: Int) -> CGFloat {
        return 16
    }
    
    func tableView(_ tableView: UITableView, viewForHeaderInSection section: Int) -> UIView? {
        return UIView()
    }
    
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard let cell = tableView.dequeueReusableCell(withIdentifier: "CategoryCell", for: indexPath) as? PhotoCategoryCell else {
            return UITableViewCell()
        }
        let category = categories[indexPath.row]
        cell.configure(with: category)
        return cell
    }
    
    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let category = categories[indexPath.row]
        AnalyticsManager.shared.logPhotoCategorySelected(category: category.analyticsName, count: category.count)
        
        let gridVC = PhotoGridViewController(categoryType: category.type, categoryTitle: category.title)
        gridVC.hidesBottomBarWhenPushed = true
        navigationController?.pushViewController(gridVC, animated: true)
    }
    
    // MARK: - RecentlyDeletedCardDelegate
    
    func didTapOpenPhotos() {
        AnalyticsManager.shared.logRecentlyDeletedGuideOpened(source: "photos_tab")
        if let url = URL(string: "photos-redirect://") {
            UIApplication.shared.open(url, options: [:], completionHandler: nil)
        }
    }
}

// MARK: - PhotoCategoryCell Custom Component
class PhotoCategoryCell: UITableViewCell {
    
    private let iconContainer = UIView()
    private let iconView = UIImageView()
    private let titleLabel = UILabel()
    private let countLabel = UILabel()
    
    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        setupUI()
    }
    
    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }
    
    private func setupUI() {
        accessoryType = .disclosureIndicator
        
        iconContainer.layer.cornerRadius = 10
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
        
        countLabel.font = .systemFont(ofSize: 15, weight: .bold)
        countLabel.textColor = .secondaryLabel
        countLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(countLabel)
        
        NSLayoutConstraint.activate([
            iconContainer.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            iconContainer.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            iconContainer.widthAnchor.constraint(equalToConstant: 36),
            iconContainer.heightAnchor.constraint(equalToConstant: 36),
            
            iconView.centerXAnchor.constraint(equalTo: iconContainer.centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: iconContainer.centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 20),
            iconView.heightAnchor.constraint(equalToConstant: 20),
            
            titleLabel.leadingAnchor.constraint(equalTo: iconContainer.trailingAnchor, constant: 16),
            titleLabel.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            
            countLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -8),
            countLabel.centerYAnchor.constraint(equalTo: contentView.centerYAnchor)
        ])
    }
    
    func configure(with category: PhotoCleanerViewController.PhotoCategory) {
        titleLabel.text = category.title
        countLabel.text = "\(category.count)"
        iconContainer.backgroundColor = category.iconColor
        iconView.image = UIImage(systemName: category.icon)
    }
}
