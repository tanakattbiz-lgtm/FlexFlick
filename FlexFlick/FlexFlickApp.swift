import FlexFlickCore
import SwiftUI

@main
struct FlexFlickApp: App {
    @State private var model = SettingsModel()
    @State private var monitor = DeviceStateMonitor()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .environment(monitor)
                .monitorDeviceState(monitor)
                .onChange(of: scenePhase) { _, phase in
                    switch phase {
                    case .active: model.refreshKeyboardStatus()
                    case .background, .inactive: model.saveNow()
                    @unknown default: break
                    }
                }
        }
    }
}

struct RootView: View {
    var body: some View {
        TabView {
            Tab("ホーム", systemImage: "keyboard") {
                NavigationStack { HomeView() }
            }
            Tab("レイアウト", systemImage: "rectangle.3.group") {
                NavigationStack { LayoutSettingsView() }
            }
            Tab("入力・操作", systemImage: "hand.draw") {
                NavigationStack { InputSettingsView() }
            }
            Tab("デザイン", systemImage: "paintpalette") {
                NavigationStack { DesignSettingsView() }
            }
            Tab("プロファイル", systemImage: "person.2.crop.square.stack") {
                NavigationStack { ProfilesView() }
            }
        }
    }
}
