import SwiftUI

struct ButtonsTab: View {
    @EnvironmentObject private var state: AppState
    @State private var selectedProfileID: UUID?

    private var selectedProfile: AppProfile {
        if let id = selectedProfileID {
            return state.profile(withID: id)
        }
        return state.activeProfile()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            profileHeader

            if state.isLearning {
                LearnBanner()
                Button("Cancel Learn") { state.cancelLearn() }
            }

            if let last = state.lastLearnedButtonID, !state.isLearning {
                Text("Last learned: \(ButtonIDs.label(for: last)) (\(last))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if !state.detectedButtons.isEmpty {
                detectedSection
            }

            Divider()

            if selectedProfile.mappings.isEmpty {
                Text("No buttons mapped in this profile yet. Use “Learn Button” and press a button on your mouse, or add a known button below.")
                    .foregroundStyle(.secondary)
            } else {
                List {
                    ForEach(selectedProfile.mappings) { mapping in
                        ButtonMappingRow(profileID: selectedProfile.id, mapping: mapping)
                    }
                }
                .listStyle(.inset)
            }

            HStack {
                Button {
                    state.beginLearn(.newMapping(profileID: selectedProfile.id))
                } label: {
                    Label("Learn Button", systemImage: "record.circle")
                }
                .keyboardShortcut("l", modifiers: [.command])

                Menu {
                    ForEach(3...8, id: \.self) { n in
                        Button("Button \(n + 1) (CG \(n))") {
                            state.addButtonMapping(
                                profileID: selectedProfile.id,
                                buttonID: ButtonIDs.cg(n),
                                label: ButtonIDs.label(for: ButtonIDs.cg(n)),
                                action: .missionControl
                            )
                        }
                    }
                } label: {
                    Label("Add Known Button", systemImage: "plus")
                }

                Spacer()
            }
        }
        .padding(16)
        .onAppear { if selectedProfileID == nil { selectedProfileID = state.activeProfileID() } }
    }

    private var profileHeader: some View {
        HStack(spacing: 12) {
            Picker("Profile", selection: profileBinding) {
                ForEach(state.config.profiles) { profile in
                    Text(profile.isDefault ? "\(profile.name) (default)" : profile.name).tag(profile.id)
                }
            }
            .pickerStyle(.menu)
            .frame(width: 240)

            if let bundle = selectedProfile.bundleID {
                Text(bundle).font(.caption).foregroundStyle(.secondary)
            } else {
                Text("Applies in every app").font(.caption).foregroundStyle(.secondary)
            }

            Spacer()

            if let name = state.frontmostAppName, let bundle = state.frontmostBundleID,
               !state.config.profiles.contains(where: { $0.bundleID == bundle }) {
                Button("Add Profile for \(name)") { state.addProfileForFrontmost() }
            }
        }
    }

    private var profileBinding: Binding<UUID> {
        Binding(
            get: { selectedProfile.id },
            set: { selectedProfileID = $0 }
        )
    }

    private var detectedSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Detected buttons (press buttons on your mouse — they appear here even before they're mapped)")
                .font(.headline)
            ForEach(state.detectedButtons) { detected in
                HStack {
                    Image(systemName: "computermouse")
                    Text(detected.label)
                    Text(detected.buttonID).font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button("Map…") {
                        state.addButtonMapping(profileID: selectedProfile.id,
                                               buttonID: detected.buttonID,
                                               label: detected.label,
                                               action: .missionControl)
                    }
                    .controlSize(.small)
                }
            }
        }
    }
}

private struct ButtonMappingRow: View {
    @EnvironmentObject private var state: AppState
    var profileID: UUID
    var mapping: ButtonMapping

    @State private var draftAction: MouseAction

    init(profileID: UUID, mapping: ButtonMapping) {
        self.profileID = profileID
        self.mapping = mapping
        _draftAction = State(initialValue: mapping.action ?? .none)
    }

    private var isLearningThis: Bool {
        if case .assignMapping(_, let id) = state.learningPurpose { return id == mapping.id }
        return false
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Toggle("", isOn: Binding(
                get: { mapping.enabled },
                set: { v in var m = mapping; m.enabled = v; state.updateButtonMapping(profileID: profileID, m) }
            ))
            .toggleStyle(.switch)
            .labelsHidden()
            .controlSize(.small)

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(mapping.displayLabel).font(.headline)
                    if !mapping.buttonID.isEmpty {
                        Text(mapping.buttonID).font(.caption.monospaced()).foregroundStyle(.secondary)
                    }
                    Button(isLearningThis ? "Press mouse button…" : "Learn") {
                        if isLearningThis { state.cancelLearn() }
                        else { state.beginLearn(.assignMapping(profileID: profileID, mappingID: mapping.id)) }
                    }
                    .controlSize(.small)
                }
                ActionPickerView(action: $draftAction)
            }

            Spacer()

            Button(role: .destructive) {
                state.deleteButtonMapping(profileID: profileID, mappingID: mapping.id)
            } label: {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
        }
        .padding(.vertical, 6)
        .onChange(of: draftAction) { newValue in
            var m = mapping
            m.action = newValue
            state.updateButtonMapping(profileID: profileID, m)
        }
    }
}
