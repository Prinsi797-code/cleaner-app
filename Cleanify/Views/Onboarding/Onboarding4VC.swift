import UIKit

class Onboarding4VC: UIViewController {
    
    private let scrollView = UIScrollView()
    private let contentView = UIView()
    
    // Header labels
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    
    // Option Cards Stack
    private let optionsStack = UIStackView()
    private let option1Card = OptionSelectionCard(title: L("onboarding.4.option1"), icon: "exclamationmark.triangle.fill", iconColor: .systemRed)
    private let option2Card = OptionSelectionCard(title: L("onboarding.4.option2"), icon: "photo.on.rectangle.angled", iconColor: .systemBlue)
    private let option3Card = OptionSelectionCard(title: L("onboarding.4.option3"), icon: "eye.fill", iconColor: .systemGreen)
    
    // Continue Button
    private let continueButton = UIButton(type: .system)
    
    // Banner Ad
    private let bannerContainerView = UIView()
    private var bannerHeightConstraint: NSLayoutConstraint!
    private var bannerAdHelper: CommonBannerAdHelper?
    
    private var selectedIndex: Int? {
        didSet {
            let isEnabled = selectedIndex != nil
            continueButton.isEnabled = isEnabled
            
            UIView.animate(withDuration: 0.3) {
                if isEnabled {
                    self.continueButton.alpha = 1.0
                    self.continueButton.transform = CGAffineTransform(scaleX: 1.05, y: 1.05)
                } else {
                    self.continueButton.alpha = 0.5
                    self.continueButton.transform = .identity
                }
            } completion: { _ in
                if isEnabled {
                    UIView.animate(withDuration: 0.2) {
                        self.continueButton.transform = .identity
                    }
                }
            }
        }
    }
    
    override func viewDidLoad() {
        super.viewDidLoad()
        setupTheme()
        setupUI()
        setupConstraints()
        highlightSelection(index: 1)
        
        bannerAdHelper = CommonBannerAdHelper(containerView: bannerContainerView, viewController: self, heightConstraint: bannerHeightConstraint, preloadNextOnDisplay: false)
        bannerAdHelper?.fetchRemoteConfigAndLoadBannerAd()
    }
    
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        AnalyticsManager.shared.logOnboardingStepViewed(step: 4, title: "Select Main Problem")
    }
    
    private func setupTheme() {
        view.backgroundColor = .systemBackground
    }
    
    private func setupUI() {
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.showsVerticalScrollIndicator = false
        view.addSubview(scrollView)
        
        contentView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(contentView)
        
        // Title
        titleLabel.text = L("onboarding.4.title")
        titleLabel.textColor = .label
        titleLabel.font = UIFont.roundedFont(ofSize: 32, weight: .bold)
        titleLabel.textAlignment = .center
        titleLabel.numberOfLines = 2
        titleLabel.adjustsFontSizeToFitWidth = true
        titleLabel.minimumScaleFactor = 0.5
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(titleLabel)
        
        // Subtitle
        subtitleLabel.text = L("onboarding.4.subtitle")
        subtitleLabel.textColor = .secondaryLabel
        subtitleLabel.font = UIFont.roundedFont(ofSize: 16, weight: .medium)
        subtitleLabel.textAlignment = .center
        subtitleLabel.numberOfLines = 0
        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(subtitleLabel)
        
        // Options Stack setup
        optionsStack.axis = .vertical
        optionsStack.spacing = 20
        optionsStack.alignment = .fill
        optionsStack.distribution = .fillEqually
        optionsStack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(optionsStack)
        
        optionsStack.addArrangedSubview(option1Card)
        optionsStack.addArrangedSubview(option2Card)
        optionsStack.addArrangedSubview(option3Card)
        
        option1Card.addTarget(self, action: #selector(didSelectOption1), for: .touchUpInside)
        option2Card.addTarget(self, action: #selector(didSelectOption2), for: .touchUpInside)
        option3Card.addTarget(self, action: #selector(didSelectOption3), for: .touchUpInside)
        
        // Action Button
        continueButton.backgroundColor = .label
        continueButton.setTitle(L("onboarding.4.get_started"), for: .normal)
        continueButton.setImage(UIImage(systemName: "sparkles"), for: .normal)
        continueButton.semanticContentAttribute = .forceRightToLeft
        continueButton.setTitleColor(.systemBackground, for: .normal)
        continueButton.tintColor = .systemBackground
        continueButton.titleLabel?.font = UIFont.roundedFont(ofSize: 18, weight: .bold)
        continueButton.layer.cornerRadius = 28
        
        // Add subtle shadow to button
        continueButton.layer.shadowColor = UIColor.black.cgColor
        continueButton.layer.shadowOpacity = 0.15
        continueButton.layer.shadowOffset = CGSize(width: 0, height: 8)
        continueButton.layer.shadowRadius = 16
        
        continueButton.translatesAutoresizingMaskIntoConstraints = false
        continueButton.addTarget(self, action: #selector(didTapContinue), for: .touchUpInside)
        view.addSubview(continueButton)
        
        // Banner Ad Container
        OnboardingTransitionHelper.styleBannerContainer(bannerContainerView)
        view.addSubview(bannerContainerView)
    }
    
    private func setupConstraints() {
        bannerHeightConstraint = bannerContainerView.heightAnchor.constraint(equalToConstant: 0)
        let aboveBannerConstraint = continueButton.bottomAnchor.constraint(equalTo: bannerContainerView.topAnchor, constant: -10)
        aboveBannerConstraint.priority = .defaultHigh
        
        NSLayoutConstraint.activate([
            bannerContainerView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            bannerContainerView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            bannerContainerView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            bannerHeightConstraint,
            
            continueButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            continueButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
            continueButton.heightAnchor.constraint(equalToConstant: 56),
            continueButton.bottomAnchor.constraint(lessThanOrEqualTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -12),
            aboveBannerConstraint,
            
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: continueButton.topAnchor, constant: -12),
            
            contentView.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            contentView.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            contentView.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            contentView.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            contentView.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),
            
            titleLabel.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 20),
            titleLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 24),
            titleLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -24),
            
            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 12),
            subtitleLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 32),
            subtitleLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -32),
            
            optionsStack.topAnchor.constraint(equalTo: subtitleLabel.bottomAnchor, constant: 32),
            optionsStack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 24),
            optionsStack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -24),
            optionsStack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -16),
            
            option1Card.heightAnchor.constraint(equalToConstant: 80),
            option2Card.heightAnchor.constraint(equalToConstant: 80),
            option3Card.heightAnchor.constraint(equalToConstant: 80)
        ])
    }
    
    // MARK: - Handlers
    @objc private func didSelectOption1() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        highlightSelection(index: 1)
        AnalyticsManager.shared.logOnboardingOptionSelected(id: 1, name: "My storage is full")
    }
    
    @objc private func didSelectOption2() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        highlightSelection(index: 2)
        AnalyticsManager.shared.logOnboardingOptionSelected(id: 2, name: "I want to organize photos")
    }
    
    @objc private func didSelectOption3() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        highlightSelection(index: 3)
        AnalyticsManager.shared.logOnboardingOptionSelected(id: 3, name: "I am just curious")
    }
    
    private func highlightSelection(index: Int) {
        selectedIndex = index
        option1Card.setSelected(index == 1)
        option2Card.setSelected(index == 2)
        option3Card.setSelected(index == 3)
    }
    
    @objc private func didTapContinue() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        completeOnboarding()
    }
    
    private func completeOnboarding() {
        let selectedName: String
        let selectedDisplayTitle: String
        switch selectedIndex {
        case 1:
            selectedName = "My storage is full"
            selectedDisplayTitle = L("onboarding.4.option1")
        case 2:
            selectedName = "I want to organize photos"
            selectedDisplayTitle = L("onboarding.4.option2")
        case 3:
            selectedName = "I am just curious"
            selectedDisplayTitle = L("onboarding.4.option3")
        default:
            selectedName = "My storage is full"
            selectedDisplayTitle = L("onboarding.4.option1")
        }
        AnalyticsManager.shared.logOnboardingCompleted(selectedOption: selectedName)
        
        let prepVC = OnboardingPrepViewController(
            selectedGoalTitle: selectedDisplayTitle,
            analyticsGoalName: selectedName
        )
        OnboardingTransitionHelper.pushRoot(from: self, to: prepVC)
    }
}
