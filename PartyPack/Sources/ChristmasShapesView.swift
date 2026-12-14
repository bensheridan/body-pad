import SwiftUI
import SpriteKit

struct ChristmasShapesView: View {
    @EnvironmentObject var model: GameModel
    @State private var scene = ChristmasShapesScene(size: CGSize(width: 1920, height: 1080))

    var body: some View {
        SpriteView(scene: scene, preferredFramesPerSecond: 60)
            .ignoresSafeArea()
            .onAppear { scene.model = model }
    }
}
