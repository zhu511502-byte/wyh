import Foundation
import Combine
import SwiftUI

/// 外观偏好：跟随系统 / 浅色 / 深色。
enum AppAppearance: String, CaseIterable, Identifiable {
    case system, light, dark

    var id: Self { self }

    var title: String {
        switch self {
        case .system: return "跟随系统"
        case .light: return "浅色"
        case .dark: return "深色"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    enum Keys {
        static let showFullPII = "showFullPII"
        static let candidateWindowMs = "candidateWindowMs"
        static let appearance = "appearance"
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

    /// 界面外观偏好。
    @Published var appearance: AppAppearance {
        didSet { defaults.set(appearance.rawValue, forKey: Keys.appearance) }
    }

    private init() {
        self.showFullPII = defaults.bool(forKey: Keys.showFullPII)
        let stored = defaults.integer(forKey: Keys.candidateWindowMs)
        self.candidateWindowMs = stored == 0 ? 300 : min(max(stored, 10), 3000)
        let storedAppearance = defaults.string(forKey: Keys.appearance) ?? ""
        self.appearance = AppAppearance(rawValue: storedAppearance) ?? .system
    }
}
