//
//  LocalizationManager.swift
//  Cleanify
//

import Foundation
import UIKit

extension Notification.Name {
    static let appLanguageChanged = Notification.Name("CleanifyAppLanguageChanged")
}

final class LocalizationManager {
    static let shared = LocalizationManager()

    private static let selectedLanguageKey = "Cleanify_SelectedLanguage"
    private static let hasSelectedLanguageKey = "Cleanify_HasSelectedLanguage"

    private(set) var currentLanguage: AppLanguage
    private(set) var hasSelectedLanguage: Bool

    var locale: Locale {
        currentLanguage.locale
    }

    private init() {
        if let savedCode = UserDefaults.standard.string(forKey: Self.selectedLanguageKey),
           let parsed = AppLanguage(rawValue: savedCode) {
            self.currentLanguage = parsed
        } else {
            self.currentLanguage = AppLanguage.systemDefault()
        }

        self.hasSelectedLanguage = UserDefaults.standard.bool(forKey: Self.hasSelectedLanguageKey)
        syncAppleLanguages(for: currentLanguage)
    }

    func setLanguage(_ language: AppLanguage, markSelected: Bool = true) {
        let didChange = (currentLanguage != language)
        currentLanguage = language
        UserDefaults.standard.set(language.rawValue, forKey: Self.selectedLanguageKey)
        syncAppleLanguages(for: language)

        if markSelected {
            markLanguageSelectionCompleted()
        }

        if didChange {
            NotificationCenter.default.post(name: .appLanguageChanged, object: language)
        }
    }

    func markLanguageSelectionCompleted() {
        hasSelectedLanguage = true
        UserDefaults.standard.set(true, forKey: Self.hasSelectedLanguageKey)
    }

    private func syncAppleLanguages(for language: AppLanguage) {
        UserDefaults.standard.set([language.rawValue], forKey: "AppleLanguages")
    }

    func text(_ key: String, language: AppLanguage? = nil) -> String {
        let lang = language ?? currentLanguage
        return LocalizationCatalog.string(for: key, language: lang)
    }

    func format(_ key: String, language: AppLanguage? = nil, _ args: CVarArg...) -> String {
        let lang = language ?? currentLanguage
        let template = LocalizationCatalog.string(for: key, language: lang)
        return String(format: template, locale: lang.locale, arguments: args)
    }

    func localizedDeviceName(language: AppLanguage? = nil) -> String {
        let key = UIDevice.current.userInterfaceIdiom == .pad ? "common.ipad" : "common.iphone"
        return text(key, language: language)
    }

    func scaledSize(for baseSize: CGFloat, language: AppLanguage? = nil) -> CGFloat {
        let metrics = (language ?? currentLanguage).typography
        let scale: CGFloat
        if baseSize >= 20 {
            scale = metrics.displayScale
        } else if baseSize <= 12.5 {
            scale = metrics.compactScale
        } else {
            scale = metrics.bodyScale
        }
        return (baseSize * scale).rounded(.toNearestOrAwayFromZero)
    }

    func uiFont(
        size: CGFloat,
        weight: UIFont.Weight = .regular,
        rounded: Bool = true,
        language: AppLanguage? = nil
    ) -> UIFont {
        let target = language ?? currentLanguage
        let adjusted = scaledSize(for: size, language: target)
        let base = UIFont.systemFont(ofSize: adjusted, weight: weight)
        if rounded && target.typography.allowsRounded,
           let descriptor = base.fontDescriptor.withDesign(.rounded) {
            return UIFont(descriptor: descriptor, size: adjusted)
        }
        return base
    }
}

@inline(__always)
func L(_ key: String, language: AppLanguage? = nil) -> String {
    LocalizationManager.shared.text(key, language: language)
}

@inline(__always)
func LF(_ key: String, language: AppLanguage? = nil, _ args: CVarArg...) -> String {
    let lang = language ?? LocalizationManager.shared.currentLanguage
    let template = LocalizationCatalog.string(for: key, language: lang)
    return String(format: template, locale: lang.locale, arguments: args)
}
