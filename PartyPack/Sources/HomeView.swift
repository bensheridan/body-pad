import SwiftUI

struct HomeView: View {
    @EnvironmentObject var model: GameModel
    let open: (Screen) -> Void

    var body: some View {
        ZStack {
            Image(uiImage: MenuArt.background)
                .resizable()
                .ignoresSafeArea()
            SnowOverlay()
                .ignoresSafeArea()

            VStack(spacing: 34) {
                HStack {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Party Pack")
                            .font(.system(size: 88, weight: .heavy, design: .rounded))
                            .shadow(color: .red.opacity(0.8), radius: 14)
                        Text("Your body is the controller")
                            .font(.title3)
                            .foregroundStyle(.white.opacity(0.8))
                    }
                    Spacer()
                    ForEach(0..<GameModel.playerCount, id: \.self) { slot in
                        PlayerChip(slot: slot, present: model.players[slot] != nil)
                    }
                }

                GameCards(open: open)

                HStack(spacing: 28) {
                    Button { open(.players) } label: {
                        Label("Camera & players", systemImage: "figure.2")
                    }
                    Button { model.chooseCamera() } label: {
                        Label("Choose camera", systemImage: "iphone.rear.camera")
                    }
                    Spacer()
                    Text(model.status)
                        .foregroundStyle(.white.opacity(0.85))
                        .lineLimit(1)
                        .padding(.horizontal, 26)
                        .padding(.vertical, 12)
                        .background(.black.opacity(0.45), in: Capsule())
                }
                .font(.callout)
                .focusSection()
            }
            .frame(width: 1680)
        }
        .environment(\.colorScheme, .dark)    // white text, except on the selected button
    }
}

/// Six picture cards. Kept apart from the rest so new camera frames don't redraw it.
private struct GameCards: View {
    let open: (Screen) -> Void

    private static let games: [(screen: Screen, name: String, hint: String)] = [
        (.presents, "Present Catch", "Reach and grab"),
        (.santa, "Santa Mirror", "Hats for everyone"),
        (.shapes, "Christmas Shapes", "Strike a pose"),
        (.dodge, "Snowball Dodge", "Lean, squat, smash"),
        (.race, "Reindeer Race", "Run and jump"),
        (.pong, "Body Pong", "Raise your hand"),
    ]

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(528), spacing: 48), count: 3), spacing: 40) {
            ForEach(Self.games, id: \.screen) { game in
                Button { open(game.screen) } label: {
                    Image(uiImage: MenuArt.picture(for: game.screen))
                        .resizable()
                        .frame(width: 528, height: 297)
                        .overlay(alignment: .bottom) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(game.name)
                                    .font(.system(size: 32, weight: .heavy, design: .rounded))
                                    .fixedSize()
                                Spacer()
                                Text(game.hint)
                                    .font(.system(size: 21, weight: .semibold, design: .rounded))
                                    .fixedSize()
                                    .foregroundStyle(.white.opacity(0.85))
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, 22)
                            .padding(.top, 44)
                            .padding(.bottom, 14)
                            .background(LinearGradient(colors: [.clear, .black.opacity(0.85)], startPoint: .top, endPoint: .bottom))
                        }
                }
                .buttonStyle(.card)
                .accessibilityLabel("\(game.name). \(game.hint)")
            }
        }
        .focusSection()
    }
}

/// Small "is this player here?" sign for the menu.
private struct PlayerChip: View {
    let slot: Int
    let present: Bool

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: present ? "figure.wave" : "figure.stand")
                .font(.system(size: 44))
                .foregroundStyle(present ? PlayerColors.color(slot) : .white.opacity(0.4))
            VStack(alignment: .leading, spacing: 2) {
                Text("Player \(slot + 1)")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                Text(present ? "Ready" : (slot == 0 ? "Stand on the left" : "Stand on the right"))
                    .font(.system(size: 23))
                    .foregroundStyle(.white.opacity(0.8))
            }
        }
        .frame(width: 290, height: 96)
        .background(.black.opacity(0.4), in: RoundedRectangle(cornerRadius: 24))
        .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(present ? PlayerColors.color(slot) : .white.opacity(0.25), lineWidth: 3))
    }
}

struct PlayerBadge: View {
    let slot: Int
    let present: Bool

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: present ? "figure.wave" : "figure.stand")
                .font(.system(size: 72))
                .foregroundStyle(present ? PlayerColors.color(slot) : Color.secondary.opacity(0.4))
            Text("Player \(slot + 1)")
                .font(.headline)
            Text(present ? "Ready" : (slot == 0 ? "Stand on the left" : "Stand on the right"))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(width: 260)
    }
}

enum PlayerColors {
    static func color(_ slot: Int) -> Color {
        slot == 0 ? .orange : .cyan
    }
}
