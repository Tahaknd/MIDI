import StoreKit
import UIKit

/// App Store puan isteğini olumlu anlarda gösterir.
/// Apple sistemi zaten yılda en fazla 3 kez gösterir; burada ayrıca
/// sürüm başına bir kez ve aralarında en az 60 gün olacak şekilde sınırlanır.
enum ReviewPrompter {
    enum Moment {
        /// 15 saniyeden uzun bir performans kaydı bitti.
        case recordingSaved(seconds: TimeInterval)
        /// Video oluşturuldu ve paylaşım ekranı kapandı.
        case videoShared
    }

    private static let d = UserDefaults.standard
    private static let kRecordings = "review.goodRecordings"
    private static let kVideos = "review.videosShared"
    private static let kLastVersion = "review.lastPromptVersion"
    private static let kLastDate = "review.lastPromptDate"

    @MainActor
    static func record(_ moment: Moment) {
        switch moment {
        case .recordingSaved(let seconds):
            guard seconds >= 15 else { return }
            d.set(d.integer(forKey: kRecordings) + 1, forKey: kRecordings)
        case .videoShared:
            d.set(d.integer(forKey: kVideos) + 1, forKey: kVideos)
        }
        // İlk paylaşılan videodan ya da ikinci iyi kayıttan sonra sor.
        let ready = d.integer(forKey: kVideos) >= 1 || d.integer(forKey: kRecordings) >= 2
        guard ready, allowedNow() else { return }
        // Kayıt/paylaşım ekranı kapanırken üst üste binmesin.
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            requestNow()
        }
    }

    private static func allowedNow() -> Bool {
        #if DEBUG
        // Ekran görüntüsü otomasyonunda araya girmesin.
        if d.object(forKey: "uiLaunch") != nil { return false }
        #endif
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        if d.string(forKey: kLastVersion) == version { return false }
        if let last = d.object(forKey: kLastDate) as? Date,
           Date().timeIntervalSince(last) < 60 * 24 * 3600 { return false }
        return true
    }

    @MainActor
    private static func requestNow() {
        guard let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive }) else { return }
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        d.set(version, forKey: kLastVersion)
        d.set(Date(), forKey: kLastDate)
        AppStore.requestReview(in: scene)
    }
}
