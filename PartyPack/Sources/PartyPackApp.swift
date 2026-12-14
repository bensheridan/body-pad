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
            // Only the games that put the players inside the scene pay for the cut-out.
            model.wantsCutout = (screen == .presents || screen == .dodge)
        }
    }
}
