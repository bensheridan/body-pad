import SwiftUI
import AVKit

@main
struct PartyPackApp: App {
    @StateObject private var model = GameModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
        }
    }
}

enum Screen {
    case home
    case presents
    case santa
    case shapes
    case race
    case dodge
    case pong
    case players
}

struct RootView: View {
    @EnvironmentObject var model: GameModel
    @State private var screen: Screen = .home

    /// Screens that show the players cut out of the camera instead of stick figures.
    static let cutoutScreens: Set<Screen> = []

    var body: some View {
        Group {
            switch screen {
            case .home:
                HomeView(open: { screen = $0 })
            case .presents:
                PresentCatchView()
                    .focusable()
                    .onExitCommand { screen = .home }
            case .santa:
                SantaMirrorView()
                    .focusable()
                    .onExitCommand { screen = .home }
            case .shapes:
                ChristmasShapesView()
                    .focusable()
                    .onExitCommand { screen = .home }
            case .race:
                ReindeerRaceView()
                    .focusable()
                    .onExitCommand { screen = .home }
            case .dodge:
                SnowballDodgeView()
                    .focusable()
                    .onExitCommand { screen = .home }
            case .pong:
                PongView()
                    .focusable()
                    .onExitCommand { screen = .home }
            case .players:
                PlayersView()
                    .focusable()
                    .onExitCommand { screen = .home }
            }
        }
        .continuityDevicePicker(isPresented: $model.showCameraPicker) { device in
            model.connect(continuityDevice: device)
        }
        .task {
            await model.start()
        }
        .onChange(of: screen) {
            // Players cut out into the scene: switched off for now (the mask edges look fuzzy).
            // To bring it back, add screens here, e.g. [.presents, .dodge].
            model.wantsCutout = RootView.cutoutScreens.contains(screen)
            // Moving your body doesn't count as using the remote, so stop the screen saver
            // from starting in the middle of a game.
            UIApplication.shared.isIdleTimerDisabled = screen != .home
        }
    }
}
