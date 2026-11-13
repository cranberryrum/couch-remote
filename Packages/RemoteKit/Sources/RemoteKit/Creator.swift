import Foundation

/// Who made CouchRemote, shown in both apps.
public enum Creator {
    public static let name = "Aditya Kolte"
    public static let website = URL(string: "https://adityakolte.com")!
    public static let websiteLabel = "adityakolte.com"
    public static let twitter = URL(string: "https://x.com/adityakvlte")!
    public static let twitterLabel = "@adityakvlte"
    public static let sourceCode = URL(string: "https://github.com/cranberryrum/couch-remote")!
    /// Always the newest notarized Mac DMG (each release carries an unversioned copy).
    public static let macAppDownload = URL(string: "https://github.com/cranberryrum/couch-remote/releases/latest/download/CouchRemote.dmg")!
    /// GitHub's description of the newest release; the Mac app reads its tag to see if it is behind.
    public static let latestReleaseAPI = URL(string: "https://api.github.com/repos/cranberryrum/couch-remote/releases/latest")!
    /// The iPhone app's App Store page (listed as "Couch Cursor"). No storefront in the path, so
    /// each visitor lands in their own country's store.
    public static let iPhoneAppStore = URL(string: "https://apps.apple.com/app/id6828748924")!
    /// Opens the App Store straight on the "Write a Review" sheet.
    public static let iPhoneAppReview = URL(string: "https://apps.apple.com/app/id6828748924?action=write-review")!
}
