//
//  PhotoGridViewController.swift
//  Cleanify
//
//  Created by Aniket Dhandhukiya on 14/07/26.
//

import UIKit
import Photos
import FirebaseRemoteConfig
import GoogleMobileAds

class PhotoGridViewController: UIViewController {
    
    private let categoryType: PhotoCleanerViewController.PhotoCategory.CategoryType
    private let categoryTitle: String
    
    private var collectionView: UICollectionView!
    private let bottomBar = UIView()
    private let deleteButton = UIButton(type: .system)
    
    private var isGrouped = false
    private var ungroupedAssets: [PHAsset] = []
    private var groupedAssets: [PhotoGroup] = []
    
    private var selectedAssets = Set<PHAsset>()
    
    private var cachedNativeAds: [IndexPath: NativeAd] = [:]
    private var failedAdIndexPaths = Set<IndexPath>()
    private var photoSizeCache: [String: Int64] = [:]
    private var sizeCalculationToken: Int = 0
    
    init(categoryType: PhotoCleanerViewController.PhotoCategory.CategoryType, categoryTitle: String) {
        self.categoryType = categoryType
        self.categoryTitle = categoryTitle
        super.init(nibName: nil, bundle: nil)
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        setupBackButton()
        loadAssets()
        PhotosInterstitialManager.shared.preloadInterstitialAd()
        refreshRemoteConfigOnce()
        
        NotificationCenter.default.addObserver(self, selector: #selector(handlePremiumStatusChange), name: .premiumStatusChanged, object: nil)
    }
    
    private func refreshRemoteConfigOnce() {
        guard !AdManager.shared.hasFetchedRemoteConfig else { return }
        AdManager.shared.fetchRemoteConfig { [weak self] in
            DispatchQueue.main.async {
                self?.collectionView.reloadData()
            }
        }
    }
    
    deinit {
        NotificationCenter.default.removeObserver(self)
    }
    
    @objc private func handlePremiumStatusChange() {
        if PremiumManager.shared.isPremium {
            collectionView.reloadData()
        }
    }
    
    private func setupBackButton() {
        let backButton = UIBarButtonItem(image: UIImage(systemName: "chevron.left"), style: .plain, target: self, action: #selector(didTapBackButton))
        navigationItem.leftBarButtonItem = backButton
    }
    
    @objc private func didTapBackButton() {
        PhotosInterstitialManager.shared.showAdOnBack(from: self) { [weak self] in
            self?.navigationController?.popViewController(animated: true)
        }
    }
    
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        self.navigationController?.setNavigationBarHidden(false, animated: animated)
    }
    
    private func setupUI() {
        view.backgroundColor = .systemBackground
        title = categoryTitle
        navigationItem.largeTitleDisplayMode = .never
        
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: L("common.select_all"), style: .plain, target: self, action: #selector(didTapSelectAll))
        
        // Setup Grid layout
        let layout = UICollectionViewFlowLayout()
        layout.minimumLineSpacing = 2
        layout.minimumInteritemSpacing = 2
        
        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        collectionView.backgroundColor = .systemBackground
        collectionView.delegate = self
        collectionView.dataSource = self
        collectionView.allowsMultipleSelection = true
        collectionView.register(PhotoGridCell.self, forCellWithReuseIdentifier: "PhotoCell")
        collectionView.register(PhotoNativeAdCollectionViewCell.self, forCellWithReuseIdentifier: "AdCell")
        collectionView.register(PhotoSectionHeader.self, forSupplementaryViewOfKind: UICollectionView.elementKindSectionHeader, withReuseIdentifier: "HeaderView")
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(collectionView)
        
        // Setup bottom bar
        bottomBar.backgroundColor = .secondarySystemBackground
        bottomBar.layer.shadowColor = UIColor.black.cgColor
        bottomBar.layer.shadowOpacity = 0.08
        bottomBar.layer.shadowRadius = 8
        bottomBar.layer.shadowOffset = CGSize(width: 0, height: -4)
        bottomBar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(bottomBar)
        
        deleteButton.backgroundColor = .systemRed
        deleteButton.setTitle(LF("photos.delete_selected_count", 0), for: .normal)
        deleteButton.setTitleColor(.white, for: .normal)
        deleteButton.titleLabel?.font = .systemFont(ofSize: 16, weight: .bold)
        deleteButton.layer.cornerRadius = 14
        deleteButton.translatesAutoresizingMaskIntoConstraints = false
        deleteButton.addTarget(self, action: #selector(didTapDelete), for: .touchUpInside)
        bottomBar.addSubview(deleteButton)
        
        emptyStateView.translatesAutoresizingMaskIntoConstraints = false
        emptyStateView.isHidden = true
        view.addSubview(emptyStateView)
        
        NSLayoutConstraint.activate([
            collectionView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: bottomBar.topAnchor),
            
            bottomBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            bottomBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            bottomBar.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            bottomBar.heightAnchor.constraint(equalToConstant: 84),
            
            deleteButton.topAnchor.constraint(equalTo: bottomBar.topAnchor, constant: 12),
            deleteButton.leadingAnchor.constraint(equalTo: bottomBar.leadingAnchor, constant: 24),
            deleteButton.trailingAnchor.constraint(equalTo: bottomBar.trailingAnchor, constant: -24),
            deleteButton.heightAnchor.constraint(equalToConstant: 48),
            
            emptyStateView.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyStateView.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            emptyStateView.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 32),
            emptyStateView.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -32)
        ])
    }
    
    private let emptyStateView = EmptyStateView()
    
    private func loadAssets() {
        selectedAssets.removeAll()
        
        switch categoryType {
        case .duplicates:
            isGrouped = true
            groupedAssets = PhotoScanManager.shared.duplicateGroups
            emptyStateView.configure(iconName: "square.fill.on.square.fill", title: L("photos.empty_dup_title"), subtitle: L("photos.empty_dup_sub"), iconColor: .systemPurple)
            preselectDuplicates()
        case .similar:
            isGrouped = true
            groupedAssets = PhotoScanManager.shared.similarGroups
            emptyStateView.configure(iconName: "photo.stack.fill", title: L("photos.empty_sim_title"), subtitle: L("photos.empty_sim_sub"), iconColor: .systemBlue)
            preselectDuplicates()
        case .screenshots:
            isGrouped = false
            ungroupedAssets = PhotoScanManager.shared.screenshots
            emptyStateView.configure(iconName: "iphone.circle.fill", title: L("photos.empty_ss_title"), subtitle: L("photos.empty_ss_sub"), iconColor: .systemOrange)
        case .livePhotos:
            isGrouped = false
            ungroupedAssets = PhotoScanManager.shared.livePhotos
            emptyStateView.configure(iconName: "livephoto", title: L("photos.empty_live_title"), subtitle: L("photos.empty_live_sub"), iconColor: .systemGreen)
        case .bursts:
            isGrouped = false
            ungroupedAssets = PhotoScanManager.shared.burstPhotos
            emptyStateView.configure(iconName: "burst.fill", title: L("photos.empty_burst_title"), subtitle: L("photos.empty_burst_sub"), iconColor: .systemTeal)
        case .blurry:
            isGrouped = false
            ungroupedAssets = PhotoScanManager.shared.blurryPhotos
            emptyStateView.configure(iconName: "drop.circle.fill", title: L("photos.empty_blur_title"), subtitle: L("photos.empty_blur_sub"), iconColor: .systemIndigo)
        case .all:
            isGrouped = false
            ungroupedAssets = PhotoScanManager.shared.allPhotos
            emptyStateView.configure(iconName: "photo.fill.on.rectangle.fill", title: L("photos.empty_all_title"), subtitle: L("photos.empty_all_sub"), iconColor: .systemGray)
        }
        
        let isEmpty = isGrouped ? groupedAssets.isEmpty : ungroupedAssets.isEmpty
        emptyStateView.isHidden = !isEmpty
        bottomBar.isHidden = isEmpty
        
        cachedNativeAds.removeAll()
        failedAdIndexPaths.removeAll()
        collectionView.reloadData()
        updateDeleteButtonTitle()
    }
    
    private func preselectDuplicates() {
        for group in groupedAssets {
            for asset in group.assets {
                selectedAssets.insert(asset)
            }
        }
    }
    
    private func updateDeleteButtonTitle() {
        let count = selectedAssets.count
        deleteButton.isEnabled = count > 0
        deleteButton.alpha = count > 0 ? 1.0 : 0.5
        
        let total = getTotalAssetCount()
        if total > 0 && count == total {
            navigationItem.rightBarButtonItem?.title = L("common.deselect_all")
        } else {
            navigationItem.rightBarButtonItem?.title = L("common.select_all")
        }
        
        guard count > 0 else {
            sizeCalculationToken += 1
            deleteButton.setTitle(LF("photos.delete_selected_count", 0), for: .normal)
            return
        }
        
        let snapshot = Array(selectedAssets)
        let missing = snapshot.filter { photoSizeCache[$0.localIdentifier] == nil }
        if missing.isEmpty {
            let totalBytes = snapshot.reduce(Int64(0)) { $0 + (photoSizeCache[$1.localIdentifier] ?? 0) }
            setDeleteButtonTitle(count: count, totalBytes: totalBytes)
            return
        }
        
        deleteButton.setTitle(LF("photos.delete_selected_count", count), for: .normal)
        sizeCalculationToken += 1
        let currentToken = sizeCalculationToken
        
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var computed: [String: Int64] = [:]
            for asset in missing {
                let resources = PHAssetResource.assetResources(for: asset)
                let size = resources.reduce(Int64(0)) { sum, res in
                    if let fileSize = res.value(forKey: "fileSize") as? Int64 {
                        return sum + fileSize
                    }
                    return sum
                }
                computed[asset.localIdentifier] = size
            }
            
            DispatchQueue.main.async {
                guard let self = self else { return }
                for (id, bytes) in computed {
                    self.photoSizeCache[id] = bytes
                }
                guard self.sizeCalculationToken == currentToken else { return }
                let totalBytes = snapshot.reduce(Int64(0)) { $0 + (self.photoSizeCache[$1.localIdentifier] ?? 0) }
                self.setDeleteButtonTitle(count: snapshot.count, totalBytes: totalBytes)
            }
        }
    }
    
    private func setDeleteButtonTitle(count: Int, totalBytes: Int64) {
        if totalBytes > 0 {
            let formatter = ByteCountFormatter()
            formatter.allowedUnits = [.useMB, .useGB, .useKB]
            formatter.countStyle = .file
            let sizeStr = formatter.string(fromByteCount: totalBytes)
            deleteButton.setTitle(LF("photos.delete_selected_size", count, sizeStr), for: .normal)
        } else {
            deleteButton.setTitle(LF("photos.delete_selected_count", count), for: .normal)
        }
    }
    
    @objc private func didTapSelectAll() {
        let total = getTotalAssetCount()
        let willDeselect = selectedAssets.count == total && total > 0
        AnalyticsManager.shared.logPhotoSelectAllToggled(category: categoryTitle, isSelected: !willDeselect)
        if willDeselect {
            selectedAssets.removeAll()
        } else {
            selectedAssets.removeAll()
            if isGrouped {
                for group in groupedAssets {
                    selectedAssets.insert(group.leadingAsset)
                    for asset in group.assets {
                        selectedAssets.insert(asset)
                    }
                }
            } else {
                for asset in ungroupedAssets {
                    selectedAssets.insert(asset)
                }
            }
        }
        collectionView.reloadData()
        updateDeleteButtonTitle()
    }
    
    private func getTotalAssetCount() -> Int {
        if isGrouped {
            return groupedAssets.reduce(0) { $0 + 1 + $1.assets.count }
        } else {
            return ungroupedAssets.count
        }
    }
    
    @objc private func didTapDelete() {
        guard !selectedAssets.isEmpty else { return }
        
        let assetsArray = Array(selectedAssets)
        AnalyticsManager.shared.logPhotoDeleteInitiated(category: categoryTitle, count: assetsArray.count)
        
        if !PremiumManager.shared.canDeletePhotos(count: assetsArray.count) {
            let remaining = PremiumManager.shared.getRemainingFreeDeletes()
            let message = remaining > 0 
                ? LF("common.daily_delete_limit_remaining", remaining, assetsArray.count)
                : L("common.daily_delete_limit_zero")
            
            let alert = UIAlertController(title: L("common.daily_limit_reached"), message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: L("common.upgrade_premium"), style: .default, handler: { [weak self] _ in
                if #available(iOS 15.0, *) {
                    let paywallVC = PaywallViewController()
                    paywallVC.source = "photo_grid_limit"
                    paywallVC.modalPresentationStyle = .fullScreen
                    self?.present(paywallVC, animated: true)
                }
            }))
            alert.addAction(UIAlertAction(title: L("common.cancel"), style: .cancel))
            present(alert, animated: true)
            return
        }
        
        let containsBurst = assetsArray.contains(where: { $0.representsBurst })
        
        if containsBurst {
            let alert = UIAlertController(title: L("photos.burst_alert_title"), message: L("photos.burst_alert_msg"), preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: L("common.cancel"), style: .cancel, handler: nil))
            alert.addAction(UIAlertAction(title: L("common.delete_all"), style: .destructive, handler: { [weak self] _ in
                self?.performDeletion(for: assetsArray)
            }))
            present(alert, animated: true)
        } else {
            performDeletion(for: assetsArray)
        }
    }
    
    private func performDeletion(for assetsArray: [PHAsset]) {
        let freedBytes: Int64 = assetsArray.reduce(0) { sum, asset in
            if let cached = self.photoSizeCache[asset.localIdentifier] {
                return sum + cached
            }
            let size = PHAssetResource.assetResources(for: asset).reduce(Int64(0)) { resSum, res in
                resSum + ((res.value(forKey: "fileSize") as? Int64) ?? 0)
            }
            return sum + size
        }
        
        PHPhotoLibrary.shared().performChanges {
            PHAssetChangeRequest.deleteAssets(assetsArray as NSArray)
        } completionHandler: { [weak self] success, error in
            DispatchQueue.main.async {
                if success {
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    PremiumManager.shared.recordDeletions(count: assetsArray.count)
                    if let self = self {
                        AnalyticsManager.shared.logPhotoDeleteSuccess(category: self.categoryTitle, count: assetsArray.count)
                    }
                    self?.removeDeletedAssets(assetsArray)
                    self?.loadAssets()
                    if let self = self {
                        let successVC = CleanupSuccessViewController(
                            kind: .photos,
                            itemCount: assetsArray.count,
                            freedBytes: freedBytes,
                            onDone: { [weak self] in
                                guard let self = self else { return }
                                PhotosInterstitialManager.shared.showAdIfAvailable(
                                    from: self,
                                    toggleKey: "sub_inter_show",
                                    placement: "photos_delete",
                                    cooldownSeconds: 20.0
                                ) {}
                            }
                        )
                        self.present(successVC, animated: true)
                    }
                } else if let error = error {
                    print("Error deleting assets: \(error)")
                }
            }
        }
    }
    
    private func removeDeletedAssets(_ deleted: [PHAsset]) {
        let deletedSet = Set(deleted)
        let deletedBurstIDs = Set(deleted.filter { $0.representsBurst }.compactMap { $0.burstIdentifier })
        
        PhotoScanManager.shared.screenshots.removeAll(where: { deletedSet.contains($0) || ($0.burstIdentifier != nil && deletedBurstIDs.contains($0.burstIdentifier!)) })
        PhotoScanManager.shared.livePhotos.removeAll(where: { deletedSet.contains($0) || ($0.burstIdentifier != nil && deletedBurstIDs.contains($0.burstIdentifier!)) })
        PhotoScanManager.shared.burstPhotos.removeAll(where: { deletedSet.contains($0) || ($0.burstIdentifier != nil && deletedBurstIDs.contains($0.burstIdentifier!)) })
        PhotoScanManager.shared.blurryPhotos.removeAll(where: { deletedSet.contains($0) || ($0.burstIdentifier != nil && deletedBurstIDs.contains($0.burstIdentifier!)) })
        PhotoScanManager.shared.allPhotos.removeAll(where: { deletedSet.contains($0) || ($0.burstIdentifier != nil && deletedBurstIDs.contains($0.burstIdentifier!)) })
        
        var cleanDuplicates: [PhotoGroup] = []
        for var group in PhotoScanManager.shared.duplicateGroups {
            group.assets.removeAll(where: { deletedSet.contains($0) || ($0.burstIdentifier != nil && deletedBurstIDs.contains($0.burstIdentifier!)) })
            let leadingDeleted = deletedSet.contains(group.leadingAsset) || (group.leadingAsset.burstIdentifier != nil && deletedBurstIDs.contains(group.leadingAsset.burstIdentifier!))
            if !group.assets.isEmpty && !leadingDeleted {
                cleanDuplicates.append(group)
            }
        }
        PhotoScanManager.shared.duplicateGroups = cleanDuplicates
        
        var cleanSimilars: [PhotoGroup] = []
        for var group in PhotoScanManager.shared.similarGroups {
            group.assets.removeAll(where: { deletedSet.contains($0) || ($0.burstIdentifier != nil && deletedBurstIDs.contains($0.burstIdentifier!)) })
            let leadingDeleted = deletedSet.contains(group.leadingAsset) || (group.leadingAsset.burstIdentifier != nil && deletedBurstIDs.contains(group.leadingAsset.burstIdentifier!))
            if !group.assets.isEmpty && !leadingDeleted {
                cleanSimilars.append(group)
            }
        }
        PhotoScanManager.shared.similarGroups = cleanSimilars
    }
    
    // MARK: - Native Ad Helpers (Show Native Ad every 6 groups / 9 items)
    private var isNativeAdEnabled: Bool {
        if PremiumManager.shared.isPremium || !GoogleMobileAdsConsentManager.shared.canRequestAds { return false }
        let remoteConfig = RemoteConfig.remoteConfig()
        let show = remoteConfig.configValue(forKey: "sub_native_show").boolValue
        let adID = (remoteConfig.configValue(forKey: "sub_native_id").stringValue ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return show && !adID.isEmpty && adID != "(empty string)" && (adID.contains("ca-app-pub-") || adID.contains("/"))
    }
    
    private func isAdSection(_ section: Int) -> Bool {
        guard isGrouped && isNativeAdEnabled else { return false }
        return section % 7 == 0
    }
    
    private func groupIndex(forSection section: Int) -> Int {
        guard isNativeAdEnabled else { return section }
        return section - (section / 7) - 1
    }
    
    private func isAdItem(_ item: Int) -> Bool {
        guard !isGrouped && isNativeAdEnabled else { return false }
        return item % 10 == 0
    }
    
    private func realItemIndex(forItem item: Int) -> Int {
        guard isNativeAdEnabled else { return item }
        return item - (item / 10) - 1
    }
}

// MARK: - UICollectionView Delegates
extension PhotoGridViewController: UICollectionViewDelegate, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
    
    func numberOfSections(in collectionView: UICollectionView) -> Int {
        if isGrouped {
            let count = groupedAssets.count
            if isNativeAdEnabled && count > 0 {
                return count + ((count - 1) / 6) + 1
            }
            return count
        } else {
            return 1
        }
    }
    
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        if isGrouped {
            if isAdSection(section) {
                return 1
            }
            let realGroupIdx = groupIndex(forSection: section)
            guard realGroupIdx >= 0, realGroupIdx < groupedAssets.count else { return 0 }
            return groupedAssets[realGroupIdx].assets.count + 1
        } else {
            let count = ungroupedAssets.count
            if isNativeAdEnabled && count > 0 {
                return count + ((count - 1) / 9) + 1
            }
            return count
        }
    }
    
    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let isAdSlot = isGrouped ? isAdSection(indexPath.section) : isAdItem(indexPath.item)
        if isAdSlot {
            guard let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "AdCell", for: indexPath) as? PhotoNativeAdCollectionViewCell else {
                return UICollectionViewCell()
            }
            cell.configure(
                viewController: self,
                indexPath: indexPath,
                cachedAd: cachedNativeAds[indexPath],
                analyticsPlacement: "photos_grid",
                onAdLoaded: { [weak self] loadedAd in
                    guard let self = self else { return }
                    self.cachedNativeAds[indexPath] = loadedAd
                    if self.failedAdIndexPaths.remove(indexPath) != nil {
                        self.collectionView.performBatchUpdates(nil, completion: nil)
                    }
                },
                onAdFailed: { [weak self] in
                    guard let self = self else { return }
                    if self.failedAdIndexPaths.insert(indexPath).inserted {
                        self.collectionView.performBatchUpdates(nil, completion: nil)
                    }
                }
            )
            return cell
        }
        
        guard let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "PhotoCell", for: indexPath) as? PhotoGridCell else {
            return UICollectionViewCell()
        }
        
        let asset: PHAsset
        if isGrouped {
            let realGroupIdx = groupIndex(forSection: indexPath.section)
            let group = groupedAssets[realGroupIdx]
            if indexPath.item == 0 {
                asset = group.leadingAsset
            } else {
                asset = group.assets[indexPath.item - 1]
            }
        } else {
            let realItemIdx = realItemIndex(forItem: indexPath.item)
            asset = ungroupedAssets[realItemIdx]
        }
        
        let isSelected = selectedAssets.contains(asset)
        let cachedBytes = photoSizeCache[asset.localIdentifier]
        cell.configure(with: asset, cachedFileSize: cachedBytes, isChecked: isSelected) { [weak self] id, bytes in
            self?.photoSizeCache[id] = bytes
        }
        return cell
    }
    
    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        if isGrouped {
            if isAdSection(indexPath.section) { return }
        } else {
            if isAdItem(indexPath.item) { return }
        }
        
        let asset: PHAsset
        if isGrouped {
            let realGroupIdx = groupIndex(forSection: indexPath.section)
            let group = groupedAssets[realGroupIdx]
            if indexPath.item == 0 {
                asset = group.leadingAsset
            } else {
                asset = group.assets[indexPath.item - 1]
            }
        } else {
            let realItemIdx = realItemIndex(forItem: indexPath.item)
            asset = ungroupedAssets[realItemIdx]
        }
        
        if selectedAssets.contains(asset) {
            selectedAssets.remove(asset)
        } else {
            selectedAssets.insert(asset)
        }
        
        collectionView.reloadItems(at: [indexPath])
        updateDeleteButtonTitle()
    }
    
    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, sizeForItemAt indexPath: IndexPath) -> CGSize {
        let isAdSlot = isGrouped ? isAdSection(indexPath.section) : isAdItem(indexPath.item)
        if isAdSlot {
            let width = collectionView.bounds.width - 16
            return failedAdIndexPaths.contains(indexPath)
                ? CGSize(width: width, height: 0.1)
                : CGSize(width: width, height: 188)
        }
        let columns: CGFloat = 3
        let width = floor((collectionView.bounds.width - (columns - 1) * 2) / columns)
        return CGSize(width: width, height: width)
    }
    
    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, referenceSizeForHeaderInSection section: Int) -> CGSize {
        if isGrouped {
            if isAdSection(section) {
                return .zero
            }
            return CGSize(width: collectionView.bounds.width, height: 40)
        }
        return .zero
    }
    
    func collectionView(_ collectionView: UICollectionView, viewForSupplementaryElementOfKind kind: String, at indexPath: IndexPath) -> UICollectionReusableView {
        if kind == UICollectionView.elementKindSectionHeader && isGrouped && !isAdSection(indexPath.section) {
            guard let header = collectionView.dequeueReusableSupplementaryView(ofKind: kind, withReuseIdentifier: "HeaderView", for: indexPath) as? PhotoSectionHeader else {
                return UICollectionReusableView()
            }
            let realGroupIdx = groupIndex(forSection: indexPath.section)
            header.configure(title: LF("photos.group_title", realGroupIdx + 1))
            return header
        }
        return UICollectionReusableView()
    }
}

// MARK: - PhotoNativeAdCollectionViewCell
typealias PhotoNativeAdCollectionViewCell = NativeAdGridCollectionViewCell

// MARK: - PhotoGridCell custom cell
class PhotoGridCell: UICollectionViewCell {
    
    private let imageView = UIImageView()
    private let sizeLabel = UILabel()
    private let checkContainer = UIView()
    private let checkIcon = UIImageView()
    private let burstLabel = UILabel()
    
    private var imageRequestID: PHImageRequestID?
    private var currentAssetIdentifier: String?
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        setupUI()
    }
    
    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }
    
    private func setupUI() {
        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        imageView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(imageView)
        
        // Size tag on top-left (matching VideoGridCell)
        sizeLabel.font = .systemFont(ofSize: 10, weight: .bold)
        sizeLabel.textColor = .white
        sizeLabel.backgroundColor = UIColor.black.withAlphaComponent(0.45)
        sizeLabel.layer.cornerRadius = 4
        sizeLabel.clipsToBounds = true
        sizeLabel.textAlignment = .center
        sizeLabel.isHidden = true
        sizeLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(sizeLabel)
        
        checkContainer.layer.cornerRadius = 12
        checkContainer.layer.borderWidth = 2.0
        checkContainer.layer.borderColor = UIColor.white.cgColor
        checkContainer.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(checkContainer)
        
        checkIcon.image = UIImage(systemName: "checkmark")
        checkIcon.tintColor = .white
        checkIcon.contentMode = .scaleAspectFit
        checkIcon.translatesAutoresizingMaskIntoConstraints = false
        checkContainer.addSubview(checkIcon)
        
        NSLayoutConstraint.activate([
            imageView.topAnchor.constraint(equalTo: contentView.topAnchor),
            imageView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            imageView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            
            sizeLabel.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 6),
            sizeLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 6),
            sizeLabel.heightAnchor.constraint(equalToConstant: 16),
            
            checkContainer.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 8),
            checkContainer.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -8),
            checkContainer.widthAnchor.constraint(equalToConstant: 24),
            checkContainer.heightAnchor.constraint(equalToConstant: 24),
            
            checkIcon.centerXAnchor.constraint(equalTo: checkContainer.centerXAnchor),
            checkIcon.centerYAnchor.constraint(equalTo: checkContainer.centerYAnchor),
            checkIcon.widthAnchor.constraint(equalToConstant: 12),
            checkIcon.heightAnchor.constraint(equalToConstant: 12)
        ])
    }
    
    func configure(with asset: PHAsset, cachedFileSize: Int64?, isChecked: Bool, onSizeResolved: @escaping (String, Int64) -> Void) {
        let assetID = asset.localIdentifier
        currentAssetIdentifier = assetID
        
        checkContainer.backgroundColor = isChecked ? .systemBlue : UIColor.black.withAlphaComponent(0.3)
        checkContainer.layer.borderColor = isChecked ? UIColor.systemBlue.cgColor : UIColor.white.cgColor
        checkIcon.isHidden = !isChecked
        
        if let bytes = cachedFileSize {
            applySizeText(bytes)
        } else {
            sizeLabel.isHidden = true
            DispatchQueue.global(qos: .utility).async { [weak self] in
                let resources = PHAssetResource.assetResources(for: asset)
                let bytes = resources.reduce(Int64(0)) { sum, res in
                    if let fileSize = res.value(forKey: "fileSize") as? Int64 {
                        return sum + fileSize
                    }
                    return sum
                }
                DispatchQueue.main.async {
                    onSizeResolved(assetID, bytes)
                    guard let self = self, self.currentAssetIdentifier == assetID else { return }
                    self.applySizeText(bytes)
                }
            }
        }
        
        let targetSize = CGSize(width: 200, height: 200)
        let options = PHImageRequestOptions()
        options.isNetworkAccessAllowed = true
        options.deliveryMode = .opportunistic
        
        if let requestID = imageRequestID {
            PHImageManager.default().cancelImageRequest(requestID)
        }
        
        imageRequestID = PHImageManager.default().requestImage(for: asset, targetSize: targetSize, contentMode: .aspectFill, options: options) { [weak self] image, _ in
            self?.imageView.image = image
        }
    }
    
    private func applySizeText(_ bytes: Int64) {
        guard bytes > 0 else {
            sizeLabel.isHidden = true
            return
        }
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useMB, .useGB, .useKB]
        formatter.countStyle = .file
        sizeLabel.text = " \(formatter.string(fromByteCount: bytes)) "
        sizeLabel.isHidden = false
    }
    
    override func prepareForReuse() {
        super.prepareForReuse()
        currentAssetIdentifier = nil
        sizeLabel.isHidden = true
        sizeLabel.text = nil
        if let requestID = imageRequestID {
            PHImageManager.default().cancelImageRequest(requestID)
            imageRequestID = nil
        }
        imageView.image = nil
    }
}

// MARK: - PhotoSectionHeader custom header
class PhotoSectionHeader: UICollectionReusableView {
    private let titleLabel = UILabel()
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        setupUI()
    }
    
    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupUI()
    }
    
    private func setupUI() {
        titleLabel.font = .systemFont(ofSize: 14, weight: .bold)
        titleLabel.textColor = .secondaryLabel
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(titleLabel)
        
        NSLayoutConstraint.activate([
            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }
    
    func configure(title: String) {
        titleLabel.text = title
    }
}
