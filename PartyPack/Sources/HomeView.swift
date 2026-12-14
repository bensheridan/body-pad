import SwiftUI

struct HomeView: View {
    @EnvironmentObject var model: GameModel
    let open: (Screen) -> Void

    var body: some View {
        VStack(spacing: 48) {
            VStack(spacing: 12) {
                Text("Party Pack")
                    .font(.system(size: 96, weight: .heavy, design: .rounded))
                Text("Your body is the controller")
                    .font(.title2)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 60) {
                ForEach(0..<GameModel.playerCount, id: \.self) { slot in
                    PlayerBadge(slot: slot, present: model.players[slot] != nil)
                }
            }

            LazyVGrid(columns: [GridItem(.fixed(640), spacing: 40), GridItem(.fixed(640))], spacing: 28) {
                Button { open(.presents) } label: {
                    Label("Present Catch 🎁", systemImage: "gift")
                        .frame(width: 600)
                }
                Button { open(.santa) } label: {
                    Label("Santa Mirror 🎅", systemImage: "sparkles")
                        .frame(width: 600)
                }
                Button { open(.shapes) } label: {
                    Label("Christmas Shapes ⭐️", systemImage: "figure.arms.open")
                        .frame(width: 600)
                }
                Button { open(.dodge) } label: {
                    Label("Snowball Dodge ❄️", systemImage: "figure.fall")
                        .frame(width: 600)
                }
                Button { open(.race) } label: {
                    Label("Reindeer Race 🦌", systemImage: "figure.run")
                        .frame(width: 600)
                }
                Button { open(.pong) } label: {
                    Label("Body Pong", systemImage: "figure.badminton")
                        .frame(width: 600)
                }
                Button { open(.players) } label: {
                    Label("Camera & players", systemImage: "figure.2")
                        .frame(width: 600)
                }
                Button { model.chooseCamera() } label: {
                    Label("Choose camera", systemImage: "iphone.rear.camera")
                        .frame(width: 600)
                }
            }

            Text(model.status)
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .padding(80)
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
