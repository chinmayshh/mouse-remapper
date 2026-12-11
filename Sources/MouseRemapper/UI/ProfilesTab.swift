import SwiftUI

struct ProfilesTab: View {
    @EnvironmentObject private var state: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("The profile matching the frontmost app applies; otherwise the default (global) profile is used. Per-app profiles start as a copy of the default profile's mappings.")
                .font(.callout)
                .foregroundStyle(.secondary)

            List {
                ForEach(state.config.profiles) { profile in
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: profile.bundleID == nil ? "globe" : "app.badge")
                            .font(.title3)
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 8) {
                                Text(profile.name).font(.headline)
                                if profile.isDefault {
                                    Text("Default").font(.caption).padding(.horizontal, 6).padding(.vertical, 2)
                                        .background(Color.accentColor.opacity(0.2)).cornerRadius(6)
                                }
                                if profile.bundleID == state.frontmostBundleID {
                                    Text("Frontmost now").font(.caption).foregroundStyle(.green)
                                }
                            }
                            if let bundle = profile.bundleID {
                                Text(bundle).font(.caption.monospaced()).foregroundStyle(.secondary)
                            } else {
                                Text("Global — applies in every app").font(.caption).foregroundStyle(.secondary)
                            }
                            Text("\(profile.mappings.count) button mapping(s) · \(profile.gestures.count) gesture(s)")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if !profile.isDefault {
                            Button("Make Default") { state.setDefaultProfile(id: profile.id) }
                                .controlSize(.small)
                            Button(role: .destructive, action: { state.deleteProfile(id: profile.id) }) {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            .listStyle(.inset)

            HStack {
                if let name = state.frontmostAppName, let bundle = state.frontmostBundleID {
                    if state.config.profiles.contains(where: { $0.bundleID == bundle }) {
                        Text("\(name) already has a profile.")
                            .font(.caption).foregroundStyle(.secondary)
                    } else {
                        Button("Add Profile for Frontmost App (\(name))") {
                            state.addProfileForFrontmost()
                        }
                    }
                } else {
                    Text("Bring an app to the front, then add a profile for it here.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
            }
        }
        .padding(16)
    }
}
