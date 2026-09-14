import Foundation

enum Config {
    static let supabaseURL = URL(string: "https://ejekfrdqqoyhiysndqjh.supabase.co")!
    /// Publishable key: safe to ship. Row Level Security protects the data.
    static let supabaseKey = "sb_publishable_SAZzAVi1yJKQ-EzodAUqfw_aKDW4KaZ"

    // ponytail: placeholder host until the pages in web/ are deployed; change to the real domain.
    static let websiteURL = URL(string: "https://kidneykind.app")!
    static var privacyURL: URL { websiteURL.appending(path: "privacy.html") }
    static var termsURL: URL { websiteURL.appending(path: "terms.html") }
    static var supportURL: URL { websiteURL.appending(path: "support.html") }
}
