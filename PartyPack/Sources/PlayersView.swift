import SwiftUI
import AVFoundation
import BodyKit

/// Camera preview with both players' skeletons – for setting up the camera and checking tracking.
struct PlayersView: View {
    @EnvironmentObject var model: GameModel

    var body: some View {
        ZStack {
            Color.black
            CameraPreview(previewLayer: model.capture.previewLayer)
            SkeletonsOverlay(players: model.players, videoSize: model.videoSize)
            VStack {
                HStack {
                    Text("Stand side by side about 3 m from the camera. Player 1 on the left.")
                    Spacer()
                    Text("\(Int(model.fps)) fps · \(Int(model.latencyMs)) ms")
                        .monospacedDigit()
                }
                .font(.title3)
                .padding(24)
                .background(.black.opacity(0.5))
                Spacer()
                HStack(spacing: 60) {
                    ForEach(0..<GameModel.playerCount, id: \.self) { slot in
                        PlayerBadge(slot: slot, present: model.players[slot] != nil)
                    }
                }
                .padding(24)
                .background(.black.opacity(0.5), in: RoundedRectangle(cornerRadius: 24))
                .padding(40)
            }
            .foregroundStyle(.white)
        }
        .ignoresSafeArea()
    }
}

struct CameraPreview: UIViewRepresentable {
    let previewLayer: AVCaptureVideoPreviewLayer

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.attach(previewLayer)
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {}
}

final class PreviewView: UIView {
    private var previewLayer: AVCaptureVideoPreviewLayer?

    func attach(_ layer: AVCaptureVideoPreviewLayer) {
        self.layer.addSublayer(layer)
        previewLayer = layer
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        previewLayer?.frame = bounds
        CATransaction.commit()
    }
}

/// Both players' skeletons, mirrored, in the same aspect-fit rect as the preview, plus the slot divider.
struct SkeletonsOverlay: View {
    let players: [Pose?]
    let videoSize: CGSize

    var body: some View {
        Canvas { context, size in
            let rect = aspectFitRect(content: videoSize, in: size)

            // Divider between the player regions.
            for i in 1..<players.count {
                let x = rect.minX + rect.width * CGFloat(i) / CGFloat(players.count)
                var divider = Path()
                divider.move(to: CGPoint(x: x, y: rect.minY))
                divider.addLine(to: CGPoint(x: x, y: rect.maxY))
                context.stroke(divider, with: .color(.white.opacity(0.3)),
                               style: StrokeStyle(lineWidth: 3, dash: [12, 12]))
            }

            for (slot, pose) in players.enumerated() {
                guard let pose else { continue }
                let color = PlayerColors.color(slot)
                func point(_ p: Pose.Point) -> CGPoint {
                    CGPoint(x: rect.minX + (1 - p.x) * rect.width, y: rect.minY + p.y * rect.height)
                }
                for (a, b) in Joint.bones {
                    guard let pa = pose[a], let pb = pose[b] else { continue }
                    var path = Path()
                    path.move(to: point(pa))
                    path.addLine(to: point(pb))
                    context.stroke(path, with: .color(color), lineWidth: 8)
                }
                for p in pose.joints.values {
                    let c = point(p)
                    context.fill(Path(ellipseIn: CGRect(x: c.x - 9, y: c.y - 9, width: 18, height: 18)), with: .color(.white))
                }
            }
        }
        .allowsHitTesting(false)
    }

    private func aspectFitRect(content: CGSize, in container: CGSize) -> CGRect {
        guard content.width > 0, content.height > 0 else { return CGRect(origin: .zero, size: container) }
        let scale = min(container.width / content.width, container.height / content.height)
        let size = CGSize(width: content.width * scale, height: content.height * scale)
        return CGRect(x: (container.width - size.width) / 2, y: (container.height - size.height) / 2,
                      width: size.width, height: size.height)
    }
}
