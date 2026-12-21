import Foundation
import SwiftUI

@MainActor
struct RootView: View {
    @State private var selectedTab = 0

    var body: some View {
        TabView(selection: $selectedTab) {
            StudentQueryView()
                .tabItem {
                    Label("学生", systemImage: "graduationcap")
                }
                .tag(0)
            EmployeeView()
                .tabItem {
                    Label("教职工", systemImage: "person.2")
                }
                .tag(1)
            LeaveConsoleView()
                .tabItem {
                    Label("请假", systemImage: "checklist")
                }
                .tag(2)
            LogsSettingsView()
                .tabItem {
                    Label("日志与设置", systemImage: "gearshape")
                }
                .tag(3)
        }
        .tint(Color.mayPrimary)
        .toolbarBackground(.ultraThinMaterial, for: .tabBar)
        .toolbarBackground(.visible, for: .tabBar)
    }
}
