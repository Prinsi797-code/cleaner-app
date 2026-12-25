//
//  MainTabBarController.swift
//  Cleanify
//
//  Created by Aniket Dhandhukiya on 14/07/26.
//

import UIKit

struct AppState {
    static var hasShownRescanPopup = false
}

class MainTabBarController: UITabBarController {
    
    private weak var storedNavDelegate: UINavigationControllerDelegate?
    
    override func viewDidLoad() {
        super.viewDidLoad()
        setupTabs(preservingSelectedIndex: false)
        setupAppearance()
        NotificationCenter.default.addObserver(self, selector: #selector(handleLanguageChanged), name: .appLanguageChanged, object: nil)
    }
    
    deinit {
        NotificationCenter.default.removeObserver(self)
    }
    
    @objc private func handleLanguageChanged() {
        DispatchQueue.main.async { [weak self] in
            self?.setupTabs(preservingSelectedIndex: true)
        }
    }
    
    private func setupTabs(preservingSelectedIndex: Bool) {
        let previousIndex = preservingSelectedIndex ? selectedIndex : 0
        
        let scanVC = ScanViewController()
        let photosVC = PhotoCleanerViewController()
        let videosVC = VideoCleanerViewController()
        let contactsVC = ContactCleanerViewController()
        let settingsVC = SettingsViewController()
        
        let symbolName: String
        if #available(iOS 26.0, *) {
            symbolName = "wand.and.sparkles"
        } else {
            symbolName = "wand.and.stars"
        }

        let scanNav = createNav(with: scanVC, title: L("tab.scan"), image: UIImage(systemName: symbolName))
        let photosNav = createNav(with: photosVC, title: L("tab.photos"), image: UIImage(systemName: "photo.on.rectangle"))
        let videosNav = createNav(with: videosVC, title: L("tab.videos"), image: UIImage(systemName: "video"))
        let contactsNav = createNav(with: contactsVC, title: L("tab.contacts"), image: UIImage(systemName: "person.crop.circle"))
        let settingsNav = createNav(with: settingsVC, title: L("tab.settings"), image: UIImage(systemName: "gearshape"))
        
        self.setViewControllers([scanNav, photosNav, videosNav, contactsNav, settingsNav], animated: false)
        self.selectedIndex = min(previousIndex, 4)
        
        if let navDelegate = storedNavDelegate ?? (parent as? UINavigationControllerDelegate) {
            attachNavigationDelegates(navDelegate)
        }
    }
    
    private func createNav(with rootViewController: UIViewController, title: String, image: UIImage?) -> UINavigationController {
        let nav = UINavigationController(rootViewController: rootViewController)
        nav.tabBarItem.title = title
        nav.tabBarItem.image = image
        nav.navigationBar.prefersLargeTitles = true
        return nav
    }
    
    private func setupAppearance() {
        tabBar.tintColor = UIColor(red: 37/255, green: 99/255, blue: 235/255, alpha: 1.0)
        tabBar.unselectedItemTintColor = .secondaryLabel
        
        let appearance = UITabBarAppearance()
        appearance.configureWithDefaultBackground()
        appearance.backgroundColor = .systemBackground
        
        tabBar.standardAppearance = appearance
        if #available(iOS 15.0, *) {
            tabBar.scrollEdgeAppearance = appearance
        }
    }
    
    func attachNavigationDelegates(_ delegate: UINavigationControllerDelegate) {
        storedNavDelegate = delegate
        for vc in viewControllers ?? [] {
            if let nav = vc as? UINavigationController {
                nav.delegate = delegate
            }
        }
    }
    
    override func didMove(toParent parent: UIViewController?) {
        super.didMove(toParent: parent)
        if let navDelegate = parent as? UINavigationControllerDelegate {
            attachNavigationDelegates(navDelegate)
        }
    }
}
