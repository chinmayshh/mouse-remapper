import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var state: AppState
    @State private var tab = "buttons"

    var body: some View {
        TabView(selection: $tab) {
            ButtonsTab()
                .tabItem { Label("Buttons", systemImage: "computermouse") }
                .tag("buttons")

            GesturesTab()
                .tabItem { Label("Gestures", systemImage: "hand.draw") }
                .tag("gestures")

            ProfilesTab()
                .tabItem { Label("Profiles", systemImage: "person.crop.circle") }
                .tag("profiles")

            GeneralTab()
                .tabItem { Label("General", systemImage: "gearshape") }
                .tag("general")
        }
        .frame(minWidth: 760, minHeight: 520)
    }
}
