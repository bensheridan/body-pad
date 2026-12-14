import SwiftUI
import SpriteKit

struct PongView: View {
    @EnvironmentObject var model: GameModel
    @State private var scene: PongScene = {
        let scene = PongScene(size: CGSize(width: 1920, height: 1080))
        return scene
    }()

    var body: some View {
        SpriteView(scene: scene, preferredFramesPerSecond: 60)
            .ignoresSafeArea()
            .onAppear { scene.model = model }
    }
}
