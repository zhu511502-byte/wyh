import Foundation
import Combine

final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    enum Keys {
        static let showFullPII = "showFullPII"
        static let candidateWindowMs = "candidateWindowMs"
    }

    private let defaults = UserDefaults.standard

    /// 是否在列表中显示完整身份证号/手机号（默认脱敏）。
    @Published var showFullPII: Bool {
        didSet { defaults.set(showFullPII, forKey: Keys.showFullPII) }
    }

    /// 审批候选窗口（毫秒），默认 300ms。
    @Published var candidateWindowMs: Int {
        didSet { defaults.set(candidateWindowMs, forKey: Keys.candidateWindowMs) }
    }

    private init() {
        self.showFullPII = defaults.bool(forKey: Keys.showFullPII)
        let stored = defaults.integer(forKey: Keys.candidateWindowMs)
        self.candidateWindowMs = stored == 0 ? 300 : min(max(stored, 10), 3000)
    }
}
