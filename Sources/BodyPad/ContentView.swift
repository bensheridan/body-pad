import SwiftUI
import AVFoundation
import Combine
import BodyKit

struct ContentView: View {
    @EnvironmentObject var model: AppModel
    private let accessibilityTimer = Timer.publish(every: 2, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            Divider()
            HStack(spacing: 0) {
                ZStack {
                    Color.black
                    CameraPreview(previewLayer: model.camera.previewLayer)
                    SkeletonOverlay(pose: model.pose, videoSize: model.videoSize, mirrored: true)
                    if model.cameraStatus != "Running" {
                        Text(model.cameraStatus)
                            .foregroundStyle(.white)
                            .padding()
                    }
                    calibrationOverlay
                    pauseOverlay
                }
                Divider()
                FeaturePanel()
                    .frame(width: 280)
            }
            Divider()
            statusBar
        }
        .onReceive(accessibilityTimer) { _ in model.refreshAccessibility() }
    }

    @ViewBuilder
    private var calibrationOverlay: some View {
        switch model.calibrationState {
        case .countdown(let n):
            Text("\(n)")
                .font(.system(size: 120, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .shadow(radius: 10)
        case .capturing:
            Text("Hold still")
                .font(.system(size: 48, weight: .bold, design: .rounded))
                .foregroundStyle(.yellow)
                .shadow(radius: 10)
        default:
            EmptyView()
        }
    }

    @ViewBuilder
    private var pauseOverlay: some View {
        if model.pauseProgress > 0 {
            VStack(spacing: 12) {
                ZStack {
                    Circle().stroke(Color.white.opacity(0.3), lineWidth: 10)
                    Circle()
                        .trim(from: 0, to: model.pauseProgress)
                        .stroke(Color.orange, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                .frame(width: 90, height: 90)
                Text(model.armState == .paused ? "Hold to resume" : "Hold to pause")
                    .font(.title2.bold())
                    .foregroundStyle(.white)
            }
            .shadow(radius: 10)
        } else if model.armState == .paused {
            VStack {
                Text("PAUSED")
                    .font(.system(size: 64, weight: .heavy, design: .rounded))
                    .foregroundStyle(.orange)
                Text("Cross your arms for 1 s to resume")
                    .font(.title3)
                    .foregroundStyle(.white)
            }
            .shadow(radius: 10)
        }
    }

    private var toolbar: some View {
        HStack {
            Picker("Camera", selection: $model.selectedDeviceID) {
                ForEach(model.devices, id: \.uniqueID) { device in
                    Text(device.localizedName).tag(Optional(device.uniqueID))
                }
            }
            .frame(maxWidth: 320)
            Button("Refresh") { model.refreshDevices() }
            Spacer()
            if model.accessibilityTrusted {
                Label("Accessibility granted", systemImage: "checkmark.shield")
                    .foregroundStyle(.green)
            } else {
                Button {
                    Permissions.promptForAccessibility()
                } label: {
                    Label("Grant Accessibility (needed for key output)", systemImage: "exclamationmark.shield")
                }
            }
        }
        .padding(8)
    }

    private var statusBar: some View {
        HStack(spacing: 16) {
            Circle()
                .fill(model.pose == nil ? Color.red : Color.green)
                .frame(width: 10, height: 10)
            Text(model.pose == nil ? "No body detected" : "Tracking")
            Text("Joints: \(model.pose?.joints.count ?? 0)/\(Joint.allCases.count)")
            Text("\(Int(model.fps)) fps")
            Text("\(Int(model.videoSize.width))×\(Int(model.videoSize.height))")
            Spacer()
        }
        .font(.system(.caption, design: .monospaced))
        .padding(8)
    }
}

/// Hosts the AVCaptureVideoPreviewLayer.
struct CameraPreview: NSViewRepresentable {
    let previewLayer: AVCaptureVideoPreviewLayer

    func makeNSView(context: Context) -> PreviewHostView {
        let view = PreviewHostView()
        view.attach(previewLayer)
        return view
    }

    func updateNSView(_ nsView: PreviewHostView, context: Context) {}
}

final class PreviewHostView: NSView {
    private var previewLayer: AVCaptureVideoPreviewLayer?

    func attach(_ layer: AVCaptureVideoPreviewLayer) {
        self.layer = CALayer()
        wantsLayer = true
        self.layer?.addSublayer(layer)
        previewLayer = layer
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        previewLayer?.frame = bounds
        CATransaction.commit()
    }
}

/// Draws the skeleton in the same aspect-fit rect the preview layer uses.
struct SkeletonOverlay: View {
    let pose: Pose?
    let videoSize: CGSize
    let mirrored: Bool

    var body: some View {
        Canvas { context, size in
            guard let pose else { return }
            let rect = aspectFitRect(content: videoSize, in: size)

            func screenPoint(_ p: Pose.Point) -> CGPoint {
                let x = mirrored ? 1 - p.x : p.x
                return CGPoint(x: rect.minX + x * rect.width, y: rect.minY + p.y * rect.height)
            }

            for (a, b) in Joint.bones {
                guard let pa = pose[a], let pb = pose[b] else { continue }
                var path = Path()
                path.move(to: screenPoint(pa))
                path.addLine(to: screenPoint(pb))
                context.stroke(path, with: .color(.green.opacity(0.85)), lineWidth: 4)
            }

            for (joint, p) in pose.joints {
                let c = screenPoint(p)
                let r = 6.0
                let color: Color = joint.isLeft ? .orange : (joint.isRight ? .cyan : .white)
                context.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)), with: .color(color))
            }
        }
        .allowsHitTesting(false)
    }

    private func aspectFitRect(content: CGSize, in container: CGSize) -> CGRect {
        guard content.width > 0, content.height > 0 else { return CGRect(origin: .zero, size: container) }
        let scale = min(container.width / content.width, container.height / content.height)
        let size = CGSize(width: content.width * scale, height: content.height * scale)
        return CGRect(
            x: (container.width - size.width) / 2,
            y: (container.height - size.height) / 2,
            width: size.width,
            height: size.height
        )
    }
}
