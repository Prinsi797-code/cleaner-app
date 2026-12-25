import UIKit

class Onboarding1VC: UIViewController {
    
    private let scrollView = UIScrollView()
    private let contentView = UIView()
    
    // Header labels
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    
    // Illustration
    private let illustrationShadowContainer = UIView()
    private let illustrationView = UIImageView()
    
    // Highlight Section
    private let highlightContainer = UIView()
    private let highlightTitleLabel = UILabel()
    private let highlightDescLabel = UILabel()
    
    // Continue Button
    private let nextButton = UIButton(type: .system)
    
    // Banner Ad
    private let bannerContainerView = UIView()
    private var bannerHeightConstraint: NSLayoutConstraint!
    private var bannerAdHelper: CommonBannerAdHelper?
    
    private var deviceName: String {
        return LocalizationManager.shared.localizedDeviceName()
    }
    
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        setupUI()
        setupConstraints()
        
        bannerAdHelper = CommonBannerAdHelper(containerView: bannerContainerView, viewController: self, heightConstraint: bannerHeightConstraint)
        bannerAdHelper?.fetchRemoteConfigAndLoadBannerAd()
    }
    
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        AnalyticsManager.shared.logOnboardingStepViewed(step: 1, title: "Welcome")
    }
    
    private func setupUI() {
        scrollView.showsVerticalScrollIndicator = false
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)
        
        contentView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(contentView)
        
        // Title
        titleLabel.text = LF("onboarding.1.title", deviceName)
        titleLabel.textColor = .label
        titleLabel.font = UIFont.roundedFont(ofSize: 34, weight: .bold)
        titleLabel.textAlignment = .center
        titleLabel.numberOfLines = 2
        titleLabel.adjustsFontSizeToFitWidth = true
        titleLabel.minimumScaleFactor = 0.7
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(titleLabel)
        
        // Subtitle
        subtitleLabel.text = LF("onboarding.1.subtitle", deviceName)
        subtitleLabel.textColor = .secondaryLabel
        subtitleLabel.font = UIFont.roundedFont(ofSize: 16, weight: .medium)
        subtitleLabel.textAlignment = .center
        subtitleLabel.numberOfLines = 0
        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(subtitleLabel)
        
        // Illustration Container with Shadow
        illustrationShadowContainer.layer.shadowColor = UIColor.black.cgColor
        illustrationShadowContainer.layer.shadowOpacity = 0.16
        illustrationShadowContainer.layer.shadowOffset = CGSize(width: 0, height: 12)
        illustrationShadowContainer.layer.shadowRadius = 18
        illustrationShadowContainer.layer.masksToBounds = false
        illustrationShadowContainer.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(illustrationShadowContainer)
        
        // Inner rounded image view
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        let imageName = isPad ? "OnboardingStorage_iPad" : "OnboardingStorage"
        illustrationView.image = UIImage(named: imageName) ?? UIImage(named: "OnboardingStorage")
        illustrationView.contentMode = .scaleAspectFill
        illustrationView.layer.cornerRadius = 24
        illustrationView.clipsToBounds = true
        illustrationView.translatesAutoresizingMaskIntoConstraints = false
        illustrationShadowContainer.addSubview(illustrationView)
        
        // Highlight Card (No icon, just text)
        highlightContainer.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(highlightContainer)
        
        highlightTitleLabel.text = L("onboarding.1.highlight_title")
        highlightTitleLabel.textColor = .label
        highlightTitleLabel.font = UIFont.roundedFont(ofSize: 17, weight: .bold)
        highlightTitleLabel.textAlignment = .center
        highlightTitleLabel.translatesAutoresizingMaskIntoConstraints = false
        highlightContainer.addSubview(highlightTitleLabel)
        
        highlightDescLabel.text = L("onboarding.1.highlight_desc")
        highlightDescLabel.textColor = .secondaryLabel
        highlightDescLabel.font = UIFont.roundedFont(ofSize: 14, weight: .medium)
        highlightDescLabel.textAlignment = .center
        highlightDescLabel.numberOfLines = 0
        highlightDescLabel.translatesAutoresizingMaskIntoConstraints = false
        highlightContainer.addSubview(highlightDescLabel)
        
        // Action Button
        nextButton.backgroundColor = .label
        nextButton.setTitle(L("common.continue_arrow"), for: .normal)
        nextButton.setImage(UIImage(systemName: "arrow.right"), for: .normal)
        nextButton.semanticContentAttribute = .forceRightToLeft
        nextButton.setTitleColor(.systemBackground, for: .normal)
        nextButton.tintColor = .systemBackground
        nextButton.titleLabel?.font = UIFont.roundedFont(ofSize: 18, weight: .bold)
        nextButton.layer.cornerRadius = 28
        
        // Add subtle shadow to button
        nextButton.layer.shadowColor = UIColor.black.cgColor
        nextButton.layer.shadowOpacity = 0.15
        nextButton.layer.shadowOffset = CGSize(width: 0, height: 8)
        nextButton.layer.shadowRadius = 16
        
        nextButton.translatesAutoresizingMaskIntoConstraints = false
        nextButton.addTarget(self, action: #selector(didTapNext), for: .touchUpInside)
        view.addSubview(nextButton)
        
        // Banner Ad Container
        OnboardingTransitionHelper.styleBannerContainer(bannerContainerView)
        view.addSubview(bannerContainerView)
    }
    
    private func setupConstraints() {
        bannerHeightConstraint = bannerContainerView.heightAnchor.constraint(equalToConstant: 0)
        let aboveBannerConstraint = nextButton.bottomAnchor.constraint(equalTo: bannerContainerView.topAnchor, constant: -10)
        aboveBannerConstraint.priority = .defaultHigh
        
        NSLayoutConstraint.activate([
            bannerContainerView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            bannerContainerView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            bannerContainerView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            bannerHeightConstraint,
            
            nextButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            nextButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
            nextButton.heightAnchor.constraint(equalToConstant: 56),
            nextButton.bottomAnchor.constraint(lessThanOrEqualTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -12),
            aboveBannerConstraint,
            
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: nextButton.topAnchor, constant: -12),
            
            contentView.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            contentView.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            contentView.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            contentView.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            contentView.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),
            
            titleLabel.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 16),
            titleLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 24),
            titleLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -24),
            
            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 10),
            subtitleLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 32),
            subtitleLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -32),
            
            illustrationShadowContainer.topAnchor.constraint(equalTo: subtitleLabel.bottomAnchor, constant: 24),
            illustrationShadowContainer.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
            illustrationShadowContainer.heightAnchor.constraint(equalTo: view.heightAnchor, multiplier: 0.35),
            illustrationShadowContainer.widthAnchor.constraint(equalTo: illustrationShadowContainer.heightAnchor, multiplier: 0.85),
            
            illustrationView.topAnchor.constraint(equalTo: illustrationShadowContainer.topAnchor),
            illustrationView.leadingAnchor.constraint(equalTo: illustrationShadowContainer.leadingAnchor),
            illustrationView.trailingAnchor.constraint(equalTo: illustrationShadowContainer.trailingAnchor),
            illustrationView.bottomAnchor.constraint(equalTo: illustrationShadowContainer.bottomAnchor),
            
            highlightContainer.topAnchor.constraint(equalTo: illustrationShadowContainer.bottomAnchor, constant: 22),
            highlightContainer.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 24),
            highlightContainer.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -24),
            highlightContainer.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -16),
            
            highlightTitleLabel.topAnchor.constraint(equalTo: highlightContainer.topAnchor, constant: 8),
            highlightTitleLabel.leadingAnchor.constraint(equalTo: highlightContainer.leadingAnchor),
            highlightTitleLabel.trailingAnchor.constraint(equalTo: highlightContainer.trailingAnchor),
            
            highlightDescLabel.topAnchor.constraint(equalTo: highlightTitleLabel.bottomAnchor, constant: 6),
            highlightDescLabel.leadingAnchor.constraint(equalTo: highlightContainer.leadingAnchor, constant: 12),
            highlightDescLabel.trailingAnchor.constraint(equalTo: highlightContainer.trailingAnchor, constant: -12),
            highlightDescLabel.bottomAnchor.constraint(equalTo: highlightContainer.bottomAnchor)
        ])
    }
    
    @objc private func didTapNext() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        AnalyticsManager.shared.logOnboardingNextClicked(fromStep: 1)
        OnboardingTransitionHelper.pushRoot(from: self, to: Onboarding2VC())
    }
}
