//
//  String+Localized.swift
//  WorkoutDataKit
//

import Foundation

public extension String {
    /// The translation of this string from the `Localizable` table of the main bundle, or the string itself if there is none.
    ///
    /// Used for strings that are not `LocalizedStringKey` literals, e.g. titles that come from the model.
    var localized: String {
        Bundle.main.localizedString(forKey: self, value: self, table: nil)
    }
    
    /// The translation of this string from the given table of the main bundle, or the string itself if there is none.
    func localized(table: String) -> String {
        Bundle.main.localizedString(forKey: self, value: self, table: table)
    }
}
