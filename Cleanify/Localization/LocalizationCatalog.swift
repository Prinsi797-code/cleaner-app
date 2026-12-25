//
//  LocalizationCatalog.swift
//  Cleanify
//

import Foundation

enum LocalizationCatalog {
    private static let tables: [AppLanguage: [String: String]] = [
        .english: StringsEN.values,
        .spanish: StringsES.values,
        .french: StringsFR.values,
        .portuguese: StringsPT.values,
        .russian: StringsRU.values,
        .korean: StringsKO.values,
        .german: StringsDE.values,
        .italian: StringsIT.values,
        .japanese: StringsJA.values,
        .indonesian: StringsID.values,
        .chineseSimplified: StringsZHHans.values,
        .hindi: StringsHI.values
    ]

    static func string(for key: String, language: AppLanguage) -> String {
        if let localized = tables[language]?[key], !localized.isEmpty {
            return localized
        }
        if let fallback = tables[.english]?[key], !fallback.isEmpty {
            return fallback
        }
        return key
    }

    static var allEnglishKeys: Set<String> {
        Set(StringsEN.values.keys)
    }

    static func dictionary(for language: AppLanguage) -> [String: String] {
        tables[language] ?? StringsEN.values
    }
}
