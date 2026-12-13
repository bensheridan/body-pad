import SwiftUI
import AppKit

/// Window for managing profiles and editing bindings. Changes apply live and save automatically.
struct BindingsEditor: View {
    @EnvironmentObject var model: AppModel
    @State private var selection: UUID?
    @State private var profileAlert: ProfileAlert?
    @State private var profileNameDraft = ""
    @State private var confirmDelete = false
    @State private var confirmReset = false

    enum ProfileAlert { case new, duplicate, rename }

    var body: some View {
        NavigationSplitView {
            VStack(spacing: 0) {
                profileBar
                    .padding(8)
                Divider()
                List(selection: $selection) {
                    ForEach(model.bindings) { binding in
                        BindingListRow(binding: binding, active: model.activeBindings.contains(binding.id))
                            .tag(binding.id)
                    }
                    .onMove { from, to in model.bindings.move(fromOffsets: from, toOffset: to) }
                }
                Divider()
                HStack(spacing: 12) {
                    Button { selection = model.addBinding() } label: { Image(systemName: "plus") }
                        .help("Add binding")
                    Button {
                        if let id = selection { selection = model.duplicateBinding(id) }
                    } label: { Image(systemName: "plus.square.on.square") }
                        .help("Duplicate binding")
                        .disabled(selection == nil)
                    Button {
                        if let id = selection { model.deleteBinding(id); selection = nil }
                    } label: { Image(systemName: "minus") }
                        .help("Delete binding")
                        .disabled(selection == nil)
                    Spacer()
                }
                .buttonStyle(.borderless)
                .padding(8)
            }
            .navigationSplitViewColumnWidth(min: 240, ideal: 280)
        } detail: {
            if let id = selection, let proxy = bindingProxy(id) {
                BindingDetail(binding: proxy)
            } else {
                Text("Select a binding, or press + to add one.")
                    .foregroundStyle(.secondary)
            }
        }
        .onChange(of: model.activeProfile) { selection = nil }
        .alert(alertTitle, isPresented: alertShown) {
            TextField("Profile name", text: $profileNameDraft)
            Button("Cancel", role: .cancel) {}
            Button(alertConfirmTitle) { applyProfileAlert() }
        }
        .confirmationDialog("Delete profile \"\(model.activeProfile)\"?", isPresented: $confirmDelete) {
            Button("Delete", role: .destructive) { model.deleteActiveProfile() }
        } message: {
            Text("Its bindings file is removed. This can't be undone.")
        }
        .confirmationDialog("Reset \"\(model.activeProfile)\" to the default bindings?", isPresented: $confirmReset) {
            Button("Reset", role: .destructive) { model.resetActiveProfileToDefaults(); selection = nil }
        } message: {
            Text("Your edits to this profile are replaced.")
        }
    }

    // MARK: Profile bar

    private var profileBar: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Picker("Profile", selection: $model.activeProfile) {
                    ForEach(model.profiles, id: \.self) { Text($0).tag($0) }
                }
                .disabled(model.armState != .disarmed)
                Menu {
                    Button("New from defaults…") { startAlert(.new) }
                    Button("Duplicate…") { startAlert(.duplicate) }
                    Button("Rename…") { startAlert(.rename) }
                    Divider()
                    Button("Reset to defaults…") { confirmReset = true }
                    Button("Delete…", role: .destructive) { confirmDelete = true }
                        .disabled(model.profiles.count < 2)
                    Divider()
                    Button("Open JSON file") { model.openActiveProfileFile() }
                    Button("Show in Finder") { model.revealProfileInFinder() }
                    Button("Reload from disk") { model.reloadProfiles() }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }
            if model.armState != .disarmed {
                Text("Disarm to switch profiles.").font(.caption).foregroundStyle(.secondary)
            }
            if let error = model.bindingsError {
                Text(error).font(.caption).foregroundStyle(.red)
            }
        }
    }

    private func startAlert(_ kind: ProfileAlert) {
        switch kind {
        case .new: profileNameDraft = "New profile"
        case .duplicate: profileNameDraft = "\(model.activeProfile) copy"
        case .rename: profileNameDraft = model.activeProfile
        }
        profileAlert = kind
    }

    private var alertShown: Binding<Bool> {
        Binding(get: { profileAlert != nil }, set: { if !$0 { profileAlert = nil } })
    }

    private var alertTitle: String {
        switch profileAlert {
        case .new: return "New profile"
        case .duplicate: return "Duplicate profile"
        case .rename: return "Rename profile"
        case nil: return ""
        }
    }

    private var alertConfirmTitle: String {
        profileAlert == .rename ? "Rename" : "Create"
    }

    private func applyProfileAlert() {
        switch profileAlert {
        case .new: model.createProfile(named: profileNameDraft, copyingCurrent: false)
        case .duplicate: model.createProfile(named: profileNameDraft, copyingCurrent: true)
        case .rename: model.renameActiveProfile(to: profileNameDraft)
        case nil: break
        }
        profileAlert = nil
    }

    /// A binding to one KeyBinding by id, so edits survive reordering and deletion of others.
    private func bindingProxy(_ id: UUID) -> Binding<KeyBinding>? {
        guard let snapshot = model.bindings.first(where: { $0.id == id }) else { return nil }
        return Binding(
            get: { model.bindings.first(where: { $0.id == id }) ?? snapshot },
            set: { newValue in
                if let index = model.bindings.firstIndex(where: { $0.id == id }) {
                    model.bindings[index] = newValue
                }
            }
        )
    }
}

struct BindingListRow: View {
    let binding: KeyBinding
    let active: Bool

    var body: some View {
        HStack {
            Circle()
                .fill(active ? Color.green : Color.secondary.opacity(0.3))
                .frame(width: 8, height: 8)
            VStack(alignment: .leading, spacing: 1) {
                Text(binding.name)
                    .foregroundStyle(binding.isEnabled ? .primary : .secondary)
                Text(binding.key + (binding.isTap ? " · tap" : " · hold"))
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if !binding.isEnabled {
                Text("off").font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Binding detail

struct BindingDetail: View {
    @EnvironmentObject var model: AppModel
    @Binding var binding: KeyBinding

    private var isActive: Bool { model.activeBindings.contains(binding.id) }

    var body: some View {
        Form {
            Section {
                TextField("Name", text: $binding.name)
                Toggle("Enabled", isOn: Binding(get: { binding.isEnabled }, set: { binding.enabled = $0 }))
                LabeledContent("Key") {
                    HStack {
                        TextField("e.g. 1, SPACE, CTRL+A", text: $binding.key)
                            .frame(width: 160)
                        KeyRecorderButton(key: $binding.key)
                        if KeyCombo(binding.key) == nil {
                            Label("Unknown key", systemImage: "exclamationmark.triangle")
                                .foregroundStyle(.orange)
                        }
                    }
                }
                Picker("Mode", selection: $binding.mode) {
                    Text("Hold – key stays down while the pose is held").tag("hold")
                    Text("Tap – one press when the pose starts").tag("tap")
                }
                if binding.isTap {
                    LabeledContent("Cooldown") {
                        HStack {
                            Slider(value: Binding(get: { binding.cooldown ?? 0.5 }, set: { binding.cooldown = $0 }),
                                   in: 0...3, step: 0.1)
                            Text(String(format: "%.1f s", binding.cooldown ?? 0.5))
                                .monospacedDigit()
                                .frame(width: 50, alignment: .trailing)
                        }
                    }
                }
                LabeledContent("Right now") {
                    HStack {
                        Circle()
                            .fill(isActive ? Color.green : Color.secondary.opacity(0.3))
                            .frame(width: 10, height: 10)
                        Text(isActive ? "Pose recognised" : "Not recognised")
                    }
                }
            } header: {
                Text("Binding")
            }

            Section {
                ForEach($binding.conditions) { $condition in
                    ConditionEditor(condition: $condition) {
                        binding.conditions.removeAll { $0.id == condition.id }
                    }
                }
                Button {
                    binding.conditions.append(Condition(feature: "rightArmRaise", op: ">", on: 0.3, off: 0.15))
                } label: {
                    Label("Add condition", systemImage: "plus")
                }
            } header: {
                Text("Conditions – all must pass")
            } footer: {
                Text("Turns on when the value crosses the green line and stays on until it crosses back over the orange line, so keys don't flicker. \"Set from pose\" gives you 3 seconds to strike the pose, then sets both lines from where you are.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

struct ConditionEditor: View {
    @EnvironmentObject var model: AppModel
    @Binding var condition: Condition
    let onDelete: () -> Void

    @State private var captureCountdown: Int?
    @State private var captureMessage: String?

    private var range: ClosedRange<Double> {
        BodyFeatures.featureInfo[condition.feature]?.range ?? -1...1
    }

    private var liveValue: Double? {
        model.features.value(named: condition.feature)
    }

    private var passingNow: Bool {
        guard let v = liveValue else { return false }
        return condition.op == "<" ? v < condition.on : v > condition.on
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Picker("Feature", selection: $condition.feature) {
                    ForEach(BodyFeatures.featureNames, id: \.self) { name in
                        Text(BodyFeatures.featureInfo[name]?.label ?? name).tag(name)
                    }
                }
                .labelsHidden()
                Picker("Comparison", selection: $condition.op) {
                    Text("above").tag(">")
                    Text("below").tag("<")
                }
                .labelsHidden()
                .frame(width: 90)
                Spacer()
                Button(role: .destructive, action: onDelete) {
                    Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
                .help("Remove condition")
            }
            HStack(spacing: 8) {
                Text("On at").foregroundStyle(.green)
                TextField("on", value: $condition.on, format: .number.precision(.fractionLength(2)))
                    .frame(width: 64)
                Text("Off at").foregroundStyle(.orange)
                TextField("off", value: $condition.off, format: .number.precision(.fractionLength(2)))
                    .frame(width: 64)
                Spacer()
                Circle()
                    .fill(passingNow ? Color.green : Color.secondary.opacity(0.3))
                    .frame(width: 8, height: 8)
                Text(liveValue.map { String(format: "now %+.2f", $0) } ?? "now —")
                    .font(.system(.caption, design: .monospaced))
            }
            ThresholdBar(value: liveValue, on: condition.on, off: condition.off, op: condition.op, range: range)
                .frame(height: 14)
            HStack {
                Button(captureCountdown.map { "Strike the pose… \($0)" } ?? "Set from pose (3 s)") { capture() }
                    .disabled(captureCountdown != nil)
                if let captureMessage {
                    Text(captureMessage).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func capture() {
        captureMessage = nil
        Task { @MainActor in
            for n in stride(from: 3, through: 1, by: -1) {
                captureCountdown = n
                try? await Task.sleep(for: .seconds(1))
            }
            captureCountdown = nil
            guard let value = model.features.value(named: condition.feature) else {
                captureMessage = "Couldn't see that part of you – check you're in frame"
                return
            }
            guard let t = model.thresholds(forCapturedValue: value, feature: condition.feature) else {
                captureMessage = "Too close to your neutral stance – exaggerate the pose"
                return
            }
            condition.op = t.op
            condition.on = t.on
            condition.off = t.off
            captureMessage = String(format: "Captured %+.2f", value)
            NSSound(named: "Tink")?.play()
        }
    }
}

/// Shows the trigger zone (green), on line, off line (orange) and the live value.
struct ThresholdBar: View {
    let value: Double?
    let on: Double
    let off: Double
    let op: String
    let range: ClosedRange<Double>

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let onX = position(on, width: w)
            let offX = position(off, width: w)
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 3).fill(Color.secondary.opacity(0.15))
                Rectangle()
                    .fill(Color.green.opacity(0.25))
                    .frame(width: max(op == "<" ? onX : w - onX, 0), height: h)
                    .offset(x: op == "<" ? 0 : onX)
                Rectangle().fill(Color.orange).frame(width: 2, height: h).offset(x: offX - 1)
                Rectangle().fill(Color.green).frame(width: 2, height: h).offset(x: onX - 1)
                if let value {
                    Circle()
                        .fill(Color.primary)
                        .frame(width: h, height: h)
                        .offset(x: position(value, width: w) - h / 2)
                }
            }
        }
    }

    private func position(_ v: Double, width: CGFloat) -> CGFloat {
        let span = range.upperBound - range.lowerBound
        guard span > 0 else { return 0 }
        let clamped = min(max(v, range.lowerBound), range.upperBound)
        return CGFloat((clamped - range.lowerBound) / span) * width
    }
}

/// Click, then press a key (with modifiers) to set it.
struct KeyRecorderButton: View {
    @Binding var key: String
    @State private var recording = false
    @State private var monitor: Any?

    var body: some View {
        Button(recording ? "Press a key…" : "Record") {
            if recording { stop() } else { start() }
        }
        .onDisappear { stop() }
    }

    private func start() {
        recording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if let name = KeyCombo.name(for: event) { key = name }
            stop()
            return nil
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        recording = false
    }
}

extension KeyCombo {
    /// "CTRL+A" etc. from a key event, or nil for keys BodyPad can't send.
    static func name(for event: NSEvent) -> String? {
        guard let keyName = KeyOutput.keyCodes.first(where: { $0.value == event.keyCode })?.key else { return nil }
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        var parts: [String] = []
        if flags.contains(.control) { parts.append("CTRL") }
        if flags.contains(.option) { parts.append("ALT") }
        if flags.contains(.shift) { parts.append("SHIFT") }
        if flags.contains(.command) { parts.append("CMD") }
        parts.append(keyName)
        return parts.joined(separator: "+")
    }
}
