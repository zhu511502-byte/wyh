import Foundation
import SwiftUI

@MainActor
struct RootView: View {
    @State private var selectedTab = 0

    var body: some View {
        // 使用系统原生 TabView 底栏：以 Xcode 27 / iOS 27 SDK 构建后自动呈现官方 Liquid Glass 悬浮玻璃底栏，
        // 并启用 iOS 26+ 的下滑收起（tabBarMinimizeBehavior）；旧工具链 / 旧系统自动回退为经典底栏。
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            tabView
                .tabBarMinimizeBehavior(.onScrollDown)
        } else {
            tabView
        }
        #else
        tabView
        #endif
    }

    private var tabView: some View {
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
                    Label("请假", systemImage: "calendar")
                }
                .tag(2)
            DataCenterView()
                .tabItem {
                    Label("数据", systemImage: "square.stack.3d.up.fill")
                }
                .tag(3)
            LogsSettingsView()
                .tabItem {
                    Label("设置", systemImage: "gearshape")
                }
                .tag(4)
        }
        .tint(.indigo)
    }
}
