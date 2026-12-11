import SwiftUI

struct GesturesTab: View {
    @EnvironmentObject private var state: AppState
    @State private var selectedProfileID: UUID?

    private var selectedProfile: AppProfile {
        if let id = selectedProfileID { return state.profile(withID: id) }
        return state.activeProfile()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Picker("Profile", selection: profileBinding) {
                    ForEach(state.config.profiles) { profile in
                        Text(profile.isDefault ? "\(profile.name) (default)" : profile.name).tag(profile.id)
                    }
                }
                .pickerStyle(.menu)
                .frame(width: 240)
                Spacer()
            }

            Text("Hold a button and move the mouse: when the cursor travels past the threshold in a direction, that direction's action fires — like a trackpad 4-finger swipe. A quick tap of the hold button (no movement) still triggers its normal button mapping, if any.")
                .font(.callout)
                .foregroundStyle(.secondary)

            if state.isLearning {
                LearnBanner()
                Button("Cancel Learn") { state.cancelLearn() }
            }

            if selectedProfile.gestures.isEmpty {
                Text("No gestures yet. Add one, learn which button to hold, then pick an action per direction.")
                    .foregroundStyle(.secondary)
            } else {
                List {
                    ForEach(selectedProfile.gestures) { gesture in
                        GestureRow(profileID: selectedProfile.id, gesture: gesture)
                    }
                }
                .listStyle(.inset)
            }

            Button {
                let id = state.addGesture(profileID: selectedProfile.id)
                state.beginLearn(.gestureHold(profileID: selectedProfile.id, gestureID: id))
            } label: {
                Label("Add Gesture (learn hold button)", systemImage: "plus")
            }
            Spacer()
        }
        .padding(16)
        .onAppear { if selectedProfileID == nil { selectedProfileID = state.activeProfileID() } }
    }

    private var profileBinding: Binding<UUID> {
        Binding(get: { selectedProfile.id }, set: { selectedProfileID = $0 })
    }
}

private struct GestureRow: View {
    @EnvironmentObject private var state: AppState
    var profileID: UUID
    var gesture: GestureMapping

    @State private var draftAction: MouseAction

    init(profileID: UUID, gesture: GestureMapping) {
        self.profileID = profileID
        self.gesture = gesture
        _draftAction = State(initialValue: gesture.action ?? .switchSpaceRight)
    }

    private var isLearningThis: Bool {
        if case .gestureHold(_, let id) = state.learningPurpose { return id == gesture.id }
        return false
    }

    private func save(_ mutate: (inout GestureMapping) -> Void) {
        var g = gesture
        mutate(&g)
        state.updateGesture(profileID: profileID, g)
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Toggle("", isOn: Binding(
                get: { gesture.enabled },
                set: { newValue in save { $0.enabled = newValue } }
            ))
            .toggleStyle(.switch)
            .labelsHidden()
            .controlSize(.small)

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text("Hold:").font(.headline)
                    Text(gesture.displayHoldLabel)
                    if !gesture.holdButtonID.isEmpty {
                        Text(gesture.holdButtonID).font(.caption.monospaced()).foregroundStyle(.secondary)
                    }
                    Button(isLearningThis ? "Press mouse button…" : "Learn") {
                        if isLearningThis { state.cancelLearn() }
                        else { state.beginLearn(.gestureHold(profileID: profileID, gestureID: gesture.id)) }
                    }
                    .controlSize(.small)

                    Text("+ swipe").font(.headline)
                    Picker("Direction", selection: Binding(
                        get: { gesture.direction },
                        set: { newValue in save { $0.direction = newValue } }
                    )) {
                        ForEach(GestureDirection.allCases) { dir in
                            Label(dir.displayName, systemImage: dir.systemImage).tag(dir)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 300)
                }

                ActionPickerView(action: $draftAction)

                HStack(spacing: 8) {
                    Text("Threshold: \(Int(gesture.threshold)) pt")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Slider(value: Binding(
                        get: { gesture.threshold },
                        set: { newValue in save { $0.threshold = newValue } }
                    ), in: 20...200, step: 5)
                    .frame(width: 180)
                }
            }

            Spacer()

            Button(role: .destructive) {
                state.deleteGesture(profileID: profileID, gestureID: gesture.id)
            } label: {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
        }
        .padding(.vertical, 6)
        .onChange(of: draftAction) { newValue in
            save { $0.action = newValue }
        }
    }
}
