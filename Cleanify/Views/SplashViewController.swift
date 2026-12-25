import UIKit

class SplashViewController: UIViewController {
    
    private let iconImageView = UIImageView()
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let activityIndicator = UIActivityIndicatorView(style: .medium)
    
    private var loadStartTime: Date?
    private var hasStartedLoad = false
    
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        setupUI()
    }
    
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !hasStartedLoad else { return }
        hasStartedLoad = true
        animateEntrance()
        loadDataAndTransition()
    }
    
    private func setupUI() {
        // App Icon
        iconImageView.image = UIImage(named: "app_icon")
        iconImageView.contentMode = .scaleAspectFit
        iconImageView.layer.cornerRadius = 28
        iconImageView.clipsToBounds = true
        iconImageView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(iconImageView)
        
        // App Icon Shadow Wrapper
        let iconShadowView = UIView()
        iconShadowView.translatesAutoresizingMaskIntoConstraints = false
        iconShadowView.backgroundColor = .clear
        iconShadowView.layer.shadowColor = UIColor.black.cgColor
        iconShadowView.layer.shadowOpacity = 0.15
        iconShadowView.layer.shadowOffset = CGSize(width: 0, height: 8)
        iconShadowView.layer.shadowRadius = 16
        view.insertSubview(iconShadowView, belowSubview: iconImageView)
        
        // Title
        titleLabel.text = L("splash.title")
        titleLabel.font = UIFont.roundedFont(ofSize: 38, weight: .bold)
        titleLabel.textColor = .label
        titleLabel.textAlignment = .center
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(titleLabel)
        
        // Subtitle
        subtitleLabel.text = L("splash.subtitle")
        subtitleLabel.font = UIFont.roundedFont(ofSize: 15, weight: .medium)
        subtitleLabel.textColor = .secondaryLabel
        subtitleLabel.textAlignment = .center
        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(subtitleLabel)
        
        // Activity Indicator
        activityIndicator.translatesAutoresizingMaskIntoConstraints = false
        activityIndicator.tintColor = .systemBlue
        activityIndicator.startAnimating()
        view.addSubview(activityIndicator)
        
        // Initial animation state
        iconImageView.transform = CGAffineTransform(scaleX: 0.6, y: 0.6)
        iconImageView.alpha = 0
        iconShadowView.transform = CGAffineTransform(scaleX: 0.6, y: 0.6)
        iconShadowView.alpha = 0
        
        titleLabel.alpha = 0
        titleLabel.transform = CGAffineTransform(translationX: 0, y: 20)
        
        subtitleLabel.alpha = 0
        subtitleLabel.transform = CGAffineTransform(translationX: 0, y: 20)
        
        activityIndicator.alpha = 0
        
        NSLayoutConstraint.activate([
            iconImageView.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            iconImageView.centerYAnchor.constraint(equalTo: view.centerYAnchor, constant: -60),
            iconImageView.widthAnchor.constraint(equalToConstant: 120),
            iconImageView.heightAnchor.constraint(equalToConstant: 120),
            
            iconShadowView.topAnchor.constraint(equalTo: iconImageView.topAnchor),
            iconShadowView.leadingAnchor.constraint(equalTo: iconImageView.leadingAnchor),
            iconShadowView.trailingAnchor.constraint(equalTo: iconImageView.trailingAnchor),
            iconShadowView.bottomAnchor.constraint(equalTo: iconImageView.bottomAnchor),
            
            titleLabel.topAnchor.constraint(equalTo: iconImageView.bottomAnchor, constant: 20),
            titleLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            titleLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            
            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 6),
            subtitleLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            subtitleLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            
            activityIndicator.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            activityIndicator.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -40)
        ])
    }
    
    private func animateEntrance() {
        
        UIView.animate(withDuration: 0.8, delay: 0.0, usingSpringWithDamping: 0.7, initialSpringVelocity: 0.6, options: .curveEaseOut, animations: {
            self.iconImageView.transform = .identity
            self.iconImageView.alpha = 1.0
        }, completion: nil)
        
        
        UIView.animate(withDuration: 0.6, delay: 0.2, options: .curveEaseOut, animations: {
            self.titleLabel.alpha = 1.0
            self.titleLabel.transform = .identity
            
            self.subtitleLabel.alpha = 1.0
            self.subtitleLabel.transform = .identity
            
            self.activityIndicator.alpha = 1.0
        }, completion: nil)
    }
    
    private func loadDataAndTransition() {
        loadStartTime = Date()
        
        checkForForceUpdate { [weak self] needsUpdate in
            guard let self = self else { return }
            if needsUpdate {
                self.activityIndicator.stopAnimating()
                self.showForceUpdateAlert()
            } else {
                DispatchQueue.global(qos: .userInitiated).async {
                    let _ = PhotoScanManager.shared.loadFromDisk()
                    let _ = VideoScanManager.shared.loadFromDisk()
                    let _ = ContactScanManager.shared.loadFromDisk()
                    
                    let elapsedTime = Date().timeIntervalSince(self.loadStartTime ?? Date())
                    let minimumDisplayDuration: TimeInterval = 1.4
                    let remainingTime = max(0, minimumDisplayDuration - elapsedTime)
                    
                    DispatchQueue.main.asyncAfter(deadline: .now() + remainingTime) {
                        self.gatherConsentAndTransition()
                    }
                }
            }
        }
    }
    
    private func gatherConsentAndTransition() {
        GoogleMobileAdsConsentManager.shared.gatherConsent(from: self) { [weak self] consentError in
            guard let self = self else { return }
            if let consentError {
                print("[SplashViewController] UMP consent error: \(consentError.localizedDescription)")
            }
            let onboardingCompleted = UserDefaults.standard.bool(forKey: "onboarding_completed")
            let hasSelectedLanguage = LocalizationManager.shared.hasSelectedLanguage
            if GoogleMobileAdsConsentManager.shared.canRequestAds {
                GoogleMobileAdsConsentManager.shared.startGoogleMobileAdsSDKIfNeeded()
                if !onboardingCompleted && hasSelectedLanguage && (AdManager.shared.hasFetchedRemoteConfig || AdManager.shared.isToggleEnabled("common_banner_show")) {
                    CommonBannerAdHelper.preloadNextBanner(from: self)
                }
            }
            
            if onboardingCompleted {
                AppOpenAdManager.shared.showColdStartAdIfAvailable(from: self, maxWaitSeconds: 3.5) { [weak self] in
                    self?.transitionToNextScreen()
                }
            } else {
                self.transitionToNextScreen()
            }
        }
    }
    
    private func checkForForceUpdate(completion: @escaping (Bool) -> Void) {
        guard let currentVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String else {
            completion(false)
            return
        }
        
        let urlString = "https://itunes.apple.com/lookup?id=6760296662"
        guard let url = URL(string: urlString) else {
            completion(false)
            return
        }
        
        let task = URLSession.shared.dataTask(with: url) { data, response, error in
            guard error == nil, let data = data else {
                DispatchQueue.main.async { completion(false) }
                return
            }
            
            do {
                if let json = try JSONSerialization.jsonObject(with: data, options: .allowFragments) as? [String: Any],
                   let results = json["results"] as? [[String: Any]],
                   let appStoreVersion = results.first?["version"] as? String {
                    
                    if currentVersion.compare(appStoreVersion, options: .numeric) == .orderedAscending {
                        DispatchQueue.main.async { completion(true) }
                        return
                    }
                }
            } catch {
                // Ignore error
            }
            
            DispatchQueue.main.async { completion(false) }
        }
        task.resume()
    }
    
    private func showForceUpdateAlert() {
        let alert = UIAlertController(title: L("splash.update_title"), message: L("splash.update_message"), preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: L("splash.update_button"), style: .default, handler: { _ in
            if let url = URL(string: "itms-apps://itunes.apple.com/app/id6760296662") {
                UIApplication.shared.open(url)
            }
        }))
        present(alert, animated: true)
    }
    
    private func transitionToNextScreen() {
        DispatchQueue.main.async {
            let activeScene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
            guard let window = self.view.window
                ?? activeScene?.windows.first(where: { $0.isKeyWindow })
                ?? activeScene?.windows.first else {
                print("⚠️ [SplashViewController] No active UIWindow found for transition")
                return
            }
            
            let onboardingCompleted = UserDefaults.standard.bool(forKey: "onboarding_completed")
            let nextVC: UIViewController
            if onboardingCompleted {
                nextVC = RootContainerVC()
            } else if !LocalizationManager.shared.hasSelectedLanguage {
                nextVC = LanguageSelectionViewController(isSettingsMode: false)
            } else {
                nextVC = Onboarding1VC()
            }
            print("🚀 [SplashViewController] Transitioning to \(type(of: nextVC))")
            
            UIView.transition(with: window, duration: 0.35, options: .transitionCrossDissolve, animations: {
                window.rootViewController = nextVC
            }, completion: nil)
        }
    }
}
