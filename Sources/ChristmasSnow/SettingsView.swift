import ServiceManagement
import SnowCore
import SwiftUI

/// Whether the app opens at login. A class rather than `@State`, whose macro needs full Xcode to build.
final class LoginItem: ObservableObject {
    @Published private(set) var isEnabled = SMAppService.mainApp.status == .enabled
    @Published private(set) var error: String?

    func set(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
        isEnabled = SMAppService.mainApp.status == .enabled
    }
}

struct SettingsView: View {
    @ObservedObject var controller: AppController
    @ObservedObject var preferences: Preferences
    @ObservedObject var loginItem: LoginItem

    private let delays: [(String, Double)] = [
        ("10 seconds", 10), ("30 seconds", 30), ("1 minute", 60), ("2 minutes", 120),
        ("5 minutes", 300), ("10 minutes", 600), ("15 minutes", 900), ("30 minutes", 1800),
    ]

    var body: some View {
        Form {
            Section("When") {
                Picker("Start after", selection: $preferences.idleSeconds) {
                    ForEach(delays, id: \.1) { Text($0.0).tag($0.1) }
                }
                Toggle("Don’t start during videos and calls", isOn: $preferences.skipDuringVideo)
                Toggle("Open at login", isOn: Binding(get: { loginItem.isEnabled }, set: loginItem.set))
                if let error = loginItem.error { Text(error).font(.callout).foregroundStyle(.red) }
            }
            Section("What falls") {
                Picker("Theme", selection: Binding(
                    get: { controller.currentTheme?.id ?? "" }, set: { preferences.themeID = $0 })) {
                    ForEach(controller.themes) { Text($0.name).tag($0.id) }
                }
                HStack {
                    ForEach(Array((controller.currentTheme?.images ?? []).prefix(8).enumerated()), id: \.offset) {
                        Image(decorative: $0.element, scale: 1).resizable().scaledToFit().frame(width: 36, height: 36)
                    }
                }
                HStack {
                    Button("Add Images…") { controller.addImages() }
                    Button("Show Theme Folder") { controller.showThemeFolder() }
                }
            }
            Section("Decorations") {
                Toggle("Christmas lights", isOn: $preferences.lights)
                Slider(value: $preferences.twinkle, in: 0.25...3) { Text("Twinkle speed") }
                    .disabled(!preferences.lights)
                Toggle("Snow settles on windows", isOn: $preferences.windowSnow)
                Toggle("Snow settles on the Dock", isOn: $preferences.dockSnow)
                Toggle("Dim the screen", isOn: $preferences.dimEnabled)
                Slider(value: $preferences.dimAmount, in: 0.1...0.8) { Text("Darkness") }
                    .disabled(!preferences.dimEnabled)
            }
            Section("Look") {
                Slider(value: $preferences.density, in: 0.25...3) { Text("Amount") }
                Slider(value: $preferences.size, in: 0.5...2) { Text("Size") }
                Slider(value: $preferences.speed, in: 0.5...2) { Text("Speed") }
                Slider(value: $preferences.wind, in: -1...1) {
                    Text("Wind")
                } minimumValueLabel: { Text("Left") } maximumValueLabel: { Text("Right") }
                Button("No Wind") { preferences.wind = 0 }.disabled(preferences.wind == 0)
            }
        }
        .formStyle(.grouped)
        .frame(width: 440, height: min(940, (NSScreen.main?.visibleFrame.height ?? 800) - 60))
    }
}
