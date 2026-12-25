//
//  AppLanguage.swift
//  Cleanify
//

import Foundation
import UIKit

struct LanguageTypography {
    let displayScale: CGFloat
    let bodyScale: CGFloat
    let compactScale: CGFloat
    let lineSpacing: CGFloat
    let allowsRounded: Bool
    let minScaleFactor: CGFloat
}

enum AppLanguage: String, CaseIterable, Identifiable, Codable {
    case english = "en"
    case spanish = "es"
    case french = "fr"
    case portuguese = "pt"
    case russian = "ru"
    case korean = "ko"
    case german = "de"
    case italian = "it"
    case japanese = "ja"
    case indonesian = "id"
    case chineseSimplified = "zh-Hans"
    case hindi = "hi"

    var id: String { rawValue }

    var localeIdentifier: String {
        switch self {
        case .chineseSimplified: return "zh_Hans"
        case .portuguese: return "pt"
        default: return rawValue
        }
    }

    /// Language hint sent to AdMob (hl parameter) so newly fetched ads match the user's selected language.
    var adMobLanguageCode: String {
        switch self {
        case .chineseSimplified: return "zh-CN"
        default: return rawValue
        }
    }

    var locale: Locale {
        Locale(identifier: localeIdentifier)
    }

    var nativeName: String {
        switch self {
        case .english: return "English"
        case .spanish: return "Español"
        case .french: return "Français"
        case .portuguese: return "Português"
        case .russian: return "Русский"
        case .korean: return "한국어"
        case .german: return "Deutsch"
        case .italian: return "Italiano"
        case .japanese: return "日本語"
        case .indonesian: return "Bahasa Indonesia"
        case .chineseSimplified: return "简体中文"
        case .hindi: return "हिन्दी"
        }
    }

    var englishName: String {
        switch self {
        case .english: return "English"
        case .spanish: return "Spanish"
        case .french: return "French"
        case .portuguese: return "Portuguese"
        case .russian: return "Russian"
        case .korean: return "Korean"
        case .german: return "German"
        case .italian: return "Italian"
        case .japanese: return "Japanese"
        case .indonesian: return "Indonesian"
        case .chineseSimplified: return "Chinese"
        case .hindi: return "Hindi"
        }
    }

    var flagEmoji: String {
        switch self {
        case .english: return "🇺🇸"
        case .spanish: return "🇪🇸"
        case .french: return "🇫🇷"
        case .portuguese: return "🇵🇹"
        case .russian: return "🇷🇺"
        case .korean: return "🇰🇷"
        case .german: return "🇩🇪"
        case .italian: return "🇮🇹"
        case .japanese: return "🇯🇵"
        case .indonesian: return "🇮🇩"
        case .chineseSimplified: return "🇨🇳"
        case .hindi: return "🇮🇳"
        }
    }

    var shortCode: String {
        switch self {
        case .english: return "EN"
        case .spanish: return "ES"
        case .french: return "FR"
        case .portuguese: return "PT"
        case .russian: return "RU"
        case .korean: return "KO"
        case .german: return "DE"
        case .italian: return "IT"
        case .japanese: return "JA"
        case .indonesian: return "ID"
        case .chineseSimplified: return "中文"
        case .hindi: return "हि"
        }
    }

    var typography: LanguageTypography {
        switch self {
        case .english:
            return LanguageTypography(displayScale: 1.00, bodyScale: 1.00, compactScale: 1.00, lineSpacing: 1.5, allowsRounded: true, minScaleFactor: 0.85)
        case .spanish, .french, .portuguese, .italian, .indonesian:
            return LanguageTypography(displayScale: 0.94, bodyScale: 0.94, compactScale: 0.88, lineSpacing: 2.0, allowsRounded: true, minScaleFactor: 0.72)
        case .german, .russian:
            return LanguageTypography(displayScale: 0.90, bodyScale: 0.90, compactScale: 0.85, lineSpacing: 2.5, allowsRounded: false, minScaleFactor: 0.68)
        case .hindi:
            return LanguageTypography(displayScale: 0.94, bodyScale: 0.94, compactScale: 0.90, lineSpacing: 4.0, allowsRounded: false, minScaleFactor: 0.75)
        case .korean:
            return LanguageTypography(displayScale: 0.94, bodyScale: 0.94, compactScale: 0.90, lineSpacing: 3.0, allowsRounded: false, minScaleFactor: 0.75)
        case .japanese, .chineseSimplified:
            return LanguageTypography(displayScale: 0.95, bodyScale: 0.95, compactScale: 0.92, lineSpacing: 3.0, allowsRounded: false, minScaleFactor: 0.78)
        }
    }

    static func systemDefault() -> AppLanguage {
        for preferred in Locale.preferredLanguages {
            let lower = preferred.lowercased()
            if lower.hasPrefix("zh") { return .chineseSimplified }
            if lower.hasPrefix("es") { return .spanish }
            if lower.hasPrefix("fr") { return .french }
            if lower.hasPrefix("pt") { return .portuguese }
            if lower.hasPrefix("ru") { return .russian }
            if lower.hasPrefix("ko") { return .korean }
            if lower.hasPrefix("de") { return .german }
            if lower.hasPrefix("it") { return .italian }
            if lower.hasPrefix("ja") { return .japanese }
            if lower.hasPrefix("id") || lower.hasPrefix("in") { return .indonesian }
            if lower.hasPrefix("hi") { return .hindi }
            if lower.hasPrefix("en") { return .english }
        }
        return .english
    }
}
