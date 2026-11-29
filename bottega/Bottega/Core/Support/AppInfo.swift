// Bottega, modified from Droppy Code. Droppy Code by Jordy Spruit (Droppy), https://getdroppycode.app. GNU AGPL v3 with additional terms, see LICENSE.
import Foundation

enum AppInfo {
    /// What the app calls itself on screen: the menu item, the window titles, About.
    static let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "Bottega"
    /// The Debug build, told apart by its bundle id's suffix (see `StorageNames`).
    static let isDevelopment = StorageNames.isDevelopment(bundleIdentifier: Bundle.main.bundleIdentifier)
    /// What the app calls itself on disk: its Application Support folder, its Keychain
    /// service, its log folder.
    ///
    /// Deliberately not derived from `name`: the display name is what the user sees and may
    /// change, while storage keyed on it would make two copies that share a display name land in
    /// the same files and overwrite each other's keys and unsent words. Everything that
    /// touches disk or the Keychain goes through here, never through `name`.
    ///
    /// Debug and Release are kept apart here too ("Bottega Dev" and "Bottega"), so a Debug and
    /// a Release copy running at once never write over each other.
    static let storageName = StorageNames.storage(isDevelopment: isDevelopment)
    /// The Keychain service Bottega's keys live under. Follows storage, not display.
    static let keychainService = storageName
    /// The subsystem every `Logger` and `OSLog` in the app reports under, so this build's
    /// entries are told apart from an installed Bottega's in Console and `log stream`.
    static let logSubsystem = Bundle.main.bundleIdentifier ?? "me.studiolo.bottega"
}
