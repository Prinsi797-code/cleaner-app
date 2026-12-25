import UIKit

class CompressionProgressViewController: UIViewController {
    
    private let imageCardView = UIView()
    private let heroImageView = UIImageView()
    private let titleLabel = UILabel()
    private let progressView = UIProgressView(progressViewStyle: .default)
    private let percentageLabel = UILabel()
    private let nativeAdContainer = UIView()
    private var nativeAdHeightConstraint: NSLayoutConstraint!
    private var nativeAdHelper: SubNativeAdHelper?
    
    override func viewDidLoad() {
        super.viewDidLoad()
        
        view.backgroundColor = .systemBackground
        let isSmallHeight = UIScreen.main.bounds.height < 740
        
        // Styled Card Container for Image
        imageCardView.translatesAutoresizingMaskIntoConstraints = false
        imageCardView.backgroundColor = UIColor.systemBlue.withAlphaComponent(0)
        imageCardView.layer.cornerRadius = 24
        imageCardView.layer.borderWidth = 1
        imageCardView.layer.borderColor = UIColor.systemBlue.withAlphaComponent(0).cgColor
        view.addSubview(imageCardView)
        
        heroImageView.image = UIImage(named: "video_compress")
        heroImageView.contentMode = .scaleAspectFit
        heroImageView.translatesAutoresizingMaskIntoConstraints = false
        imageCardView.addSubview(heroImageView)
        
        titleLabel.text = L("videos.comp_progress")
        titleLabel.font = UIFont.roundedFont(ofSize: 24, weight: .bold)
        titleLabel.textColor = .label
        titleLabel.textAlignment = .center
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(titleLabel)
        
        progressView.translatesAutoresizingMaskIntoConstraints = false
        progressView.progressTintColor = .systemBlue
        progressView.trackTintColor = .secondarySystemBackground
        progressView.layer.cornerRadius = 4
        progressView.clipsToBounds = true
        view.addSubview(progressView)
        
        percentageLabel.text = "0%"
        percentageLabel.font = UIFont.roundedFont(ofSize: 16, weight: .bold)
        percentageLabel.textColor = .systemBlue
        percentageLabel.textAlignment = .center
        percentageLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(percentageLabel)
        
        nativeAdContainer.translatesAutoresizingMaskIntoConstraints = false
        nativeAdContainer.backgroundColor = .secondarySystemGroupedBackground
        nativeAdContainer.layer.cornerRadius = 16
        nativeAdContainer.layer.cornerCurve = .continuous
        nativeAdContainer.clipsToBounds = true
        nativeAdContainer.isHidden = true
        view.addSubview(nativeAdContainer)
        
        nativeAdHeightConstraint = nativeAdContainer.heightAnchor.constraint(equalToConstant: 0)
        
        NSLayoutConstraint.activate([
            imageCardView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: isSmallHeight ? 24 : 36),
            imageCardView.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            imageCardView.widthAnchor.constraint(equalToConstant: isSmallHeight ? 200 : 230),
            imageCardView.heightAnchor.constraint(equalToConstant: isSmallHeight ? 120 : 145),
            
            heroImageView.centerXAnchor.constraint(equalTo: imageCardView.centerXAnchor),
            heroImageView.centerYAnchor.constraint(equalTo: imageCardView.centerYAnchor),
            heroImageView.widthAnchor.constraint(equalTo: imageCardView.widthAnchor, constant: -24),
            heroImageView.heightAnchor.constraint(equalTo: imageCardView.heightAnchor, constant: -16),
            
            titleLabel.topAnchor.constraint(equalTo: imageCardView.bottomAnchor, constant: 18),
            titleLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            titleLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
            
            progressView.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 20),
            progressView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 36),
            progressView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -36),
            progressView.heightAnchor.constraint(equalToConstant: 8),
            
            percentageLabel.topAnchor.constraint(equalTo: progressView.bottomAnchor, constant: 12),
            percentageLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            
            nativeAdContainer.topAnchor.constraint(equalTo: percentageLabel.bottomAnchor, constant: 24),
            nativeAdContainer.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            nativeAdContainer.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            nativeAdHeightConstraint,
            nativeAdContainer.bottomAnchor.constraint(lessThanOrEqualTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -16)
        ])
        
        setupNativeAd(isSmallHeight: isSmallHeight)
    }
    
    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if isBeingDismissed {
            nativeAdHelper?.collapse()
        }
    }
    
    private func setupNativeAd(isSmallHeight: Bool) {
        let helper = SubNativeAdHelper(
            containerView: nativeAdContainer,
            viewController: self,
            heightConstraint: nativeAdHeightConstraint,
            toggleKey: "sub_native_show",
            placementIdKey: "sub_native_id",
            analyticsPlacement: "compression_progress",
            requestKey: "compression_progress_native",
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
    
    func updateProgress(_ progress: Float) {
        progressView.setProgress(progress, animated: true)
        percentageLabel.text = "\(Int(progress * 100))%"
    }
}
