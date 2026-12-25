//
//  VideoGridViewController.swift
//  Cleanify
//
//  Created by Aniket Dhandhukiya on 14/07/26.
//

import UIKit
import Photos
import FirebaseRemoteConfig
import GoogleMobileAds

class VideoGridViewController: UIViewController {
    
    private let categoryType: VideoCleanerViewController.VideoCategory.CategoryType
    private let categoryTitle: String
    
    private var collectionView: UICollectionView!
    private let bottomBar = UIView()
    private let deleteButton = UIButton(type: .system)
    
    private var assets: [PHAsset] = []
    private var selectedAssets = Set<PHAsset>()
    private var cachedNativeAds: [IndexPath: NativeAd] = [:]
    private var failedAdIndexPaths = Set<IndexPath>()
    
    init(categoryType: VideoCleanerViewController.VideoCategory.CategoryType, categoryTitle: String) {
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
        loadAssets()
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
    
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        self.navigationController?.setNavigationBarHidden(false, animated: animated)
    }
    
    private func setupUI() {
        view.backgroundColor = .systemBackground
        title = categoryTitle
        navigationItem.largeTitleDisplayMode = .never
        
        let backButton = UIBarButtonItem(image: UIImage(systemName: "chevron.left"), style: .plain, target: self, action: #selector(handleBack))
        navigationItem.leftBarButtonItem = backButton
        
        VideosInterstitialManager.shared.preloadInterstitialAd()
        
        // Grid Layout configuration
        let layout = UICollectionViewFlowLayout()
        layout.minimumLineSpacing = 2
        layout.minimumInteritemSpacing = 2
        
        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        collectionView.backgroundColor = .systemBackground
        collectionView.delegate = self
        collectionView.dataSource = self
        collectionView.register(VideoGridCell.self, forCellWithReuseIdentifier: "VideoCell")
        collectionView.register(VideoNativeAdCollectionViewCell.self, forCellWithReuseIdentifier: "AdCell")
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(collectionView)
        
        // Bottom toolbar bar setup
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
            collectionView.topAnchor.constraint(equalTo: view.topAnchor),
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
    
    private let emptyStateView = EmptyStateView(
        iconName: "video.circle.fill",
        title: L("videos.empty_default_title"),
        subtitle: L("videos.empty_default_sub"),
        iconColor: .systemOrange
    )
    
    private func loadAssets() {
        selectedAssets.removeAll()
        
        switch categoryType {
        case .large:
            assets = VideoScanManager.shared.largeVideos
            emptyStateView.configure(iconName: "externaldrive.fill.badge.checkmark", title: L("videos.empty_large_title"), subtitle: L("videos.empty_large_sub"), iconColor: .systemOrange)
        case .old:
            assets = VideoScanManager.shared.oldVideos
            emptyStateView.configure(iconName: "clock.badge.checkmark.fill", title: L("videos.empty_old_title"), subtitle: L("videos.empty_old_sub"), iconColor: .systemBlue)
        case .all:
            assets = VideoScanManager.shared.allVideos
            emptyStateView.configure(iconName: "video.badge.checkmark", title: L("videos.empty_all_title"), subtitle: L("videos.empty_all_sub"), iconColor: .systemGreen)
        }
        
        emptyStateView.isHidden = !assets.isEmpty
        bottomBar.isHidden = assets.isEmpty
        
        cachedNativeAds.removeAll()
        failedAdIndexPaths.removeAll()
        collectionView.reloadData()
        updateDeleteButtonTitle()
    }
    
    private func updateDeleteButtonTitle() {
        let count = selectedAssets.count
        if count > 0 {
            let totalBytes = selectedAssets.reduce(Int64(0)) { sum, asset in
                sum + (VideoScanManager.shared.videoSizes[asset.localIdentifier] ?? 0)
            }
            if totalBytes > 0 {
                let formatter = ByteCountFormatter()
                formatter.allowedUnits = [.useMB, .useGB, .useKB]
                formatter.countStyle = .file
                let sizeStr = formatter.string(fromByteCount: totalBytes)
                deleteButton.setTitle(LF("photos.delete_selected_size", count, sizeStr), for: .normal)
            } else {
                deleteButton.setTitle(LF("photos.delete_selected_count", count), for: .normal)
            }
        } else {
            deleteButton.setTitle(LF("photos.delete_selected_count", 0), for: .normal)
        }
        deleteButton.isEnabled = count > 0
        deleteButton.alpha = count > 0 ? 1.0 : 0.5
    }
    
    @objc private func handleBack() {
        VideosInterstitialManager.shared.showAdOnBack(from: self) { [weak self] in
            self?.navigationController?.popViewController(animated: true)
        }
    }
    
    @objc private func didTapDelete() {
        guard !selectedAssets.isEmpty else { return }
        
        let assetsArray = Array(selectedAssets)
        let freedBytes: Int64 = assetsArray.reduce(0) { sum, asset in
            sum + (VideoScanManager.shared.videoSizes[asset.localIdentifier] ?? 0)
        }
        
        PHPhotoLibrary.shared().performChanges {
            PHAssetChangeRequest.deleteAssets(assetsArray as NSArray)
        } completionHandler: { [weak self] success, error in
            DispatchQueue.main.async {
                if success {
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    if let self = self {
                        AnalyticsManager.shared.logVideoDeleteSuccess(category: self.categoryTitle, count: assetsArray.count)
                    }
                    self?.removeDeletedAssets(assetsArray)
                    self?.loadAssets()
                    if let self = self {
                        let successVC = CleanupSuccessViewController(
                            kind: .videos,
                            itemCount: assetsArray.count,
                            freedBytes: freedBytes,
                            onDone: { [weak self] in
                                guard let self = self else { return }
                                VideosInterstitialManager.shared.showAdIfAvailable(
                                    from: self,
                                    placement: "videos_delete",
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
        
        // Remove from cached video lists
        VideoScanManager.shared.allVideos.removeAll(where: { deletedSet.contains($0) })
        VideoScanManager.shared.largeVideos.removeAll(where: { deletedSet.contains($0) })
        VideoScanManager.shared.oldVideos.removeAll(where: { deletedSet.contains($0) })
        
        for asset in deleted {
            VideoScanManager.shared.videoSizes.removeValue(forKey: asset.localIdentifier)
        }
    }
}

// MARK: - CollectionView delegate flow
extension VideoGridViewController: UICollectionViewDelegate, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
    
    private var isNativeAdEnabled: Bool {
        if PremiumManager.shared.isPremium || !GoogleMobileAdsConsentManager.shared.canRequestAds { return false }
        let remoteConfig = RemoteConfig.remoteConfig()
        let show = remoteConfig.configValue(forKey: "sub_native_show").boolValue
        let adID = (remoteConfig.configValue(forKey: "sub_native_id").stringValue ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return show && !adID.isEmpty && adID != "(empty string)" && (adID.contains("ca-app-pub-") || adID.contains("/"))
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        let assetsCount = assets.count
        if isNativeAdEnabled && assetsCount > 0 {
            return assetsCount + ((assetsCount - 1) / 9) + 1
        }
        return assetsCount
    }
    
    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        if isNativeAdEnabled && (indexPath.item == 0 || indexPath.item % 10 == 0) {
            guard let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "AdCell", for: indexPath) as? VideoNativeAdCollectionViewCell else {
                return UICollectionViewCell()
            }
            cell.configure(
                viewController: self,
                indexPath: indexPath,
                cachedAd: cachedNativeAds[indexPath],
                analyticsPlacement: "videos_grid",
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
        
        let assetIndex = isNativeAdEnabled ? indexPath.item - (indexPath.item / 10) - 1 : indexPath.item
        guard let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "VideoCell", for: indexPath) as? VideoGridCell else {
            return UICollectionViewCell()
        }
        let asset = assets[assetIndex]
        let size = VideoScanManager.shared.videoSizes[asset.localIdentifier] ?? 0
        let isSelected = selectedAssets.contains(asset)
        cell.configure(with: asset, fileSize: size, isChecked: isSelected)
        return cell
    }
    
    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        if isNativeAdEnabled && (indexPath.item == 0 || indexPath.item % 10 == 0) {
            return
        }
        
        let assetIndex = isNativeAdEnabled ? indexPath.item - (indexPath.item / 10) - 1 : indexPath.item
        let asset = assets[assetIndex]
        
        if selectedAssets.contains(asset) {
            selectedAssets.remove(asset)
        } else {
            selectedAssets.insert(asset)
        }
        
        collectionView.reloadItems(at: [indexPath])
        updateDeleteButtonTitle()
    }
    
    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, sizeForItemAt indexPath: IndexPath) -> CGSize {
        if isNativeAdEnabled && (indexPath.item == 0 || indexPath.item % 10 == 0) {
            let width = collectionView.bounds.width - 16
            return failedAdIndexPaths.contains(indexPath)
                ? CGSize(width: width, height: 0.1)
                : CGSize(width: width, height: 188)
        }
        let columns: CGFloat = 3
        let width = floor((collectionView.bounds.width - (columns - 1) * 2) / columns)
        return CGSize(width: width, height: width)
    }
}

// MARK: - VideoGridCell custom Cell
class VideoGridCell: UICollectionViewCell {
    
    private let imageView = UIImageView()
    private let durationLabel = UILabel()
    private let sizeLabel = UILabel()
    private let checkContainer = UIView()
    private let checkIcon = UIImageView()
    
    private var imageRequestID: PHImageRequestID?
    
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
        
        // Gradient overlay at bottom to see duration clearly
        let gradient = CAGradientLayer()
        gradient.frame = CGRect(x: 0, y: bounds.height - 24, width: bounds.width, height: 24)
        gradient.colors = [UIColor.clear.cgColor, UIColor.black.withAlphaComponent(0.6).cgColor]
        imageView.layer.addSublayer(gradient)
        
        // Size tag on top-left
        sizeLabel.font = .systemFont(ofSize: 10, weight: .bold)
        sizeLabel.textColor = .white
        sizeLabel.backgroundColor = UIColor.black.withAlphaComponent(0.4)
        sizeLabel.layer.cornerRadius = 4
        sizeLabel.clipsToBounds = true
        sizeLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(sizeLabel)
        
        // Duration on bottom-left
        durationLabel.font = .systemFont(ofSize: 10, weight: .bold)
        durationLabel.textColor = .white
        durationLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(durationLabel)
        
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
            
            durationLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 8),
            durationLabel.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -6),
            
            checkContainer.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -8),
            checkContainer.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -8),
            checkContainer.widthAnchor.constraint(equalToConstant: 24),
            checkContainer.heightAnchor.constraint(equalToConstant: 24),
            
            checkIcon.centerXAnchor.constraint(equalTo: checkContainer.centerXAnchor),
            checkIcon.centerYAnchor.constraint(equalTo: checkContainer.centerYAnchor),
            checkIcon.widthAnchor.constraint(equalToConstant: 12),
            checkIcon.heightAnchor.constraint(equalToConstant: 12)
        ])
    }
    
    func configure(with asset: PHAsset, fileSize: Int64, isChecked: Bool) {
        // Thumbnail request
        let options = PHImageRequestOptions()
        options.deliveryMode = .opportunistic
        options.isNetworkAccessAllowed = true
        
        if let requestID = imageRequestID {
            PHImageManager.default().cancelImageRequest(requestID)
        }
        
        imageRequestID = PHImageManager.default().requestImage(for: asset, targetSize: bounds.size, contentMode: .aspectFill, options: options) { [weak self] image, _ in
            self?.imageView.image = image
        }
        
        // Format size
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useMB, .useGB]
        formatter.countStyle = .file
        sizeLabel.text = "  \(formatter.string(fromByteCount: fileSize))  "
        
        // Format duration
        let duration = Int(asset.duration)
        let min = duration / 60
        let sec = duration % 60
        durationLabel.text = String(format: "%d:%02d", min, sec)
        
        if isChecked {
            checkContainer.backgroundColor = UIColor(red: 37/255, green: 99/255, blue: 235/255, alpha: 1.0)
            checkContainer.layer.borderColor = UIColor(red: 37/255, green: 99/255, blue: 235/255, alpha: 1.0).cgColor
            checkIcon.isHidden = false
        } else {
            checkContainer.backgroundColor = UIColor.black.withAlphaComponent(0.24)
            checkContainer.layer.borderColor = UIColor.white.cgColor
            checkIcon.isHidden = true
        }
    }
    
    override func prepareForReuse() {
        super.prepareForReuse()
        imageView.image = nil
        if let requestID = imageRequestID {
            PHImageManager.default().cancelImageRequest(requestID)
        }
    }
}

// MARK: - VideoNativeAdCollectionViewCell
typealias VideoNativeAdCollectionViewCell = NativeAdGridCollectionViewCell
