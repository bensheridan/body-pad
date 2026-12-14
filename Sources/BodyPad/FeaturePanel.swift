import SwiftUI
import BodyKit

struct FeaturePanel: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                outputSection
                Divider()
                calibrationSection
                Divider()
                bindingsSection
                Divider()
                Text("Body readouts").font(.headline)
                ForEach(BodyFeatures.rows, id: \.label) { row in
                    FeatureRow(label: row.label, value: model.features[keyPath: row.key], range: row.range)
                }
            }
            .padding(12)
        }
    }

    // MARK: Output

    private var outputSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Key output").font(.headline)
            Button(action: { model.toggleArmed() }) {
                Text(armButtonTitle)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
            }
            .buttonStyle(.borderedProminent)
            .tint(model.armState == .armed ? Color.red : (model.armState == .paused ? Color.orange : Color.accentColor))
            .disabled(!model.canArm && model.armState == .disarmed)
            if model.armState == .armed || model.armState == .paused {
                Button(model.armState == .paused ? "Resume" : "Pause") { model.togglePause() }
                    .frame(maxWidth: .infinity)
            }
            pauseSettings
            Text(armHint)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text("State: \(armStateText) · Accessibility: \(model.accessibilityTrusted ? "yes" : "no") · Calibrated: \(model.calibration != nil ? "yes" : "no")")
                .font(.system(.caption2, design: .monospaced))
                .foregroundStyle(.secondary)
            Button("Send test keys (types \"hello\")") { model.sendTestKeys() }
                .controlSize(.small)
            if let status = model.testStatus {
                Text(status).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var pauseSettings: some View {
        VStack(alignment: .leading, spacing: 4) {
            Toggle("Cross arms for 1 s to pause/resume", isOn: $model.pauseGestureEnabled)
                .font(.caption)
            HStack(spacing: 6) {
                Text("Game pause key").font(.caption)
                TextField("none", text: $model.pauseKey)
                    .frame(width: 80)
                    .font(.caption)
                KeyRecorderButton(key: $model.pauseKey)
                    .controlSize(.small)
                if !model.pauseKey.isEmpty {
                    Button { model.pauseKey = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.borderless)
                        .help("No pause key")
                }
            }
            if !model.pauseKey.isEmpty && KeyCombo(model.pauseKey) == nil {
                Text("Unknown key").font(.caption).foregroundStyle(.orange)
            }
        }
    }

    private var armStateText: String {
        switch model.armState {
        case .disarmed: return "disarmed"
        case .countdown: return "arming"
        case .armed: return "ARMED"
        case .paused: return "PAUSED"
        }
    }

    private var armButtonTitle: String {
        switch model.armState {
        case .disarmed: return "Arm"
        case .countdown(let n): return "Arming in \(n)… (switch to the game)"
        case .armed: return "ARMED – click to stop"
        case .paused: return "PAUSED – click to stop"
        }
    }

    private var armHint: String {
        if !model.accessibilityTrusted { return "Grant Accessibility (top right) to send keys." }
        if model.calibration == nil { return "Calibrate first." }
        return "⌃⌥Space arms/disarms from anywhere. Keys are released if tracking is lost."
    }

    // MARK: Calibration

    private var calibrationSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Calibration").font(.headline)
            Text(calibrationStatusText)
                .font(.caption)
                .foregroundStyle(model.calibration == nil ? .orange : .secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button(model.calibration == nil ? "Calibrate" : "Recalibrate") { model.startCalibration() }
                    .disabled(isCalibrating)
                if model.calibration != nil {
                    Button("Clear") { model.clearCalibration() }
                        .disabled(isCalibrating)
                }
            }
        }
    }

    private var isCalibrating: Bool {
        switch model.calibrationState {
        case .countdown, .capturing: return true
        default: return false
        }
    }

    private var calibrationStatusText: String {
        switch model.calibrationState {
        case .countdown(let n): return "Stand still, arms by your sides… \(n)"
        case .capturing: return "Hold still…"
        case .failed(let message): return message
        case .idle:
            return model.calibration == nil
                ? "Not calibrated. Stand where you'll play, arms down, then press Calibrate."
                : "Calibrated. Recalibrate if you move the camera or where you stand."
        }
    }

    // MARK: Bindings

    private var bindingsSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Bindings").font(.headline)
                Spacer()
                Button("Edit…") { openWindow(id: "bindings") }
                    .controlSize(.small)
            }
            Picker("Profile", selection: $model.activeProfile) {
                ForEach(model.profiles, id: \.self) { Text($0).tag($0) }
            }
            .disabled(model.armState != .disarmed)
            if let error = model.bindingsError {
                Text(error).font(.caption).foregroundStyle(.red)
            }
            ForEach(model.bindings) { binding in
                HStack {
                    Circle()
                        .fill(model.activeBindings.contains(binding.id) ? Color.green : Color.secondary.opacity(0.3))
                        .frame(width: 8, height: 8)
                    Text(binding.name).font(.caption)
                        .foregroundStyle(binding.isEnabled ? .primary : .secondary)
                    Spacer()
                    Text(binding.key + " " + binding.modeLabel)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            }
            ForEach(model.axes.filter(\.enabled)) { axis in
                HStack {
                    Circle()
                        .fill(model.activeAxes.contains(axis.id) ? Color.green : Color.secondary.opacity(0.3))
                        .frame(width: 8, height: 8)
                    Text(axis.name).font(.caption)
                    Spacer()
                    Text(axis.axis == "y" ? "mouse ↕" : "mouse ↔")
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

struct FeatureRow: View {
    let label: String
    let value: Double?
    let range: ClosedRange<Double>

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(label).font(.caption)
                Spacer()
                Text(value.map { String(format: "%+.2f", $0) } ?? "—")
                    .font(.system(.caption, design: .monospaced))
            }
            GeometryReader { geo in
                let width = geo.size.width
                let span = range.upperBound - range.lowerBound
                let zero = min(max((0 - range.lowerBound) / span, 0), 1) * width
                ZStack(alignment: .leading) {
                    Rectangle().fill(Color.secondary.opacity(0.2))
                    if let value {
                        let clamped = min(max(value, range.lowerBound), range.upperBound)
                        let pos = (clamped - range.lowerBound) / span * width
                        Rectangle()
                            .fill(Color.accentColor)
                            .frame(width: max(abs(pos - zero), 1))
                            .offset(x: min(pos, zero))
                    }
                    Rectangle().fill(Color.primary.opacity(0.6)).frame(width: 1).offset(x: zero)
                }
            }
            .frame(height: 8)
        }
    }
}
