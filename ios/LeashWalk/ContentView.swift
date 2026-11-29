import SwiftUI
import RealityKit

private let moss = Color(red: 0.11, green: 0.16, blue: 0.13)
private let moss2 = Color(red: 0.17, green: 0.25, blue: 0.2)
private let cream = Color(red: 0.95, green: 0.93, blue: 0.88)
private let leashRed = Color(red: 0.82, green: 0.33, blue: 0.23)
private let sun = Color(red: 0.91, green: 0.71, blue: 0.29)

struct ARContainer: UIViewRepresentable {
    let game: Game
    func makeUIView(context: Context) -> ARView { game.makeView() }
    func updateUIView(_ uiView: ARView, context: Context) {}
}

struct ContentView: View {
    @StateObject private var game = Game()

    var body: some View {
        ZStack {
            ARContainer(game: game).ignoresSafeArea()
            if game.started {
                HUDView(game: game)
            } else if game.ended {
                EndView(game: game)
            } else {
                StartView(game: game)
            }
        }
        .preferredColorScheme(.dark)
    }
}

// MARK: - Start

struct StartView: View {
    @ObservedObject var game: Game

    var body: some View {
        VStack {
            Spacer()
            VStack(alignment: .leading, spacing: 14) {
                Text("Leash Walk")
                    .font(.system(size: 42, weight: .black, design: .rounded))
                Text("Hold your hand out like you're gripping a leash. The cat on the other end decides where the walk goes.")
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .opacity(0.85)
                HStack(spacing: 10) {
                    CatPick(name: "Willow", detail: "Seal mitted, bossy", a: Color(red: 0.16, green: 0.12, blue: 0.1), b: Color(red: 0.71, green: 0.61, blue: 0.51),
                            selected: game.catKey == "willow") { game.chooseCat("willow") }
                    CatPick(name: "Cirrus", detail: "Blue bicolor, light", a: Color(red: 0.37, green: 0.4, blue: 0.46), b: Color(red: 0.95, green: 0.95, blue: 0.94),
                            selected: game.catKey == "cirrus") { game.chooseCat("cirrus") }
                }
                Button(action: { game.startWalk() }) {
                    Text(game.placed ? "Start walk" : "Start (finding your floor…)")
                        .font(.system(size: 18, weight: .black, design: .rounded))
                        .frame(maxWidth: .infinity, minHeight: 54)
                        .background(leashRed)
                        .foregroundColor(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 18))
                }
                VStack(alignment: .leading, spacing: 6) {
                    Label("Point the camera at the floor and move the phone slowly until she appears.", systemImage: "camera.viewfinder")
                    Label("Hold your other hand out in a loose fist. The leash clips to it.", systemImage: "hand.raised.fill")
                    Label("When she pulls, walk her way. Yanking or dragging makes her plant or flop.", systemImage: "figure.walk")
                    Label("Open your hand over her and stroke to pet. Tap Treat when she asks.", systemImage: "heart.fill")
                }
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .opacity(0.9)
                if game.best > 0 {
                    Text("Best walk: \(game.best) m").font(.system(size: 13, weight: .bold, design: .rounded)).opacity(0.7)
                }
            }
            .foregroundColor(cream)
            .padding(22)
            .background(moss.opacity(0.92))
            .clipShape(RoundedRectangle(cornerRadius: 28))
            .padding(.horizontal, 10)
            .padding(.bottom, 8)
        }
    }
}

struct CatPick: View {
    let name: String
    let detail: String
    let a: Color
    let b: Color
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                ZStack {
                    Circle().fill(b)
                    Circle().trim(from: 0, to: 0.5).fill(a).rotationEffect(.degrees(135))
                }
                .frame(width: 34, height: 34)
                VStack(alignment: .leading, spacing: 1) {
                    Text(name).font(.system(size: 17, weight: .heavy, design: .rounded))
                    Text(detail).font(.system(size: 12, weight: .semibold, design: .rounded)).opacity(0.8)
                }
                Spacer(minLength: 0)
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 62)
            .background(moss2)
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(selected ? sun : Color.clear, lineWidth: 2.5))
        }
        .foregroundColor(cream)
    }
}

// MARK: - HUD

struct HUDView: View {
    @ObservedObject var game: Game
    @State private var showMenu = false

    private var trustColor: Color {
        game.trust > 60 ? Color(red: 0.56, green: 0.81, blue: 0.42) : (game.trust > 30 ? sun : leashRed)
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text(game.coat.name)
                        Spacer()
                        Text("Trust \(game.trust)")
                    }
                    .font(.system(size: 13, weight: .heavy, design: .rounded))
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.18))
                            Capsule().fill(trustColor).frame(width: g.size.width * CGFloat(game.trust) / 100)
                        }
                    }
                    .frame(height: 8)
                }
                .padding(10)
                .frame(maxWidth: 230)
                .chip()
                Spacer(minLength: 0)
                Text("\(game.distance) m").font(.system(size: 14, weight: .heavy, design: .rounded)).padding(10).chip()
                Label("\(game.treats)", systemImage: "fish.fill").font(.system(size: 14, weight: .heavy, design: .rounded)).padding(10).chip()
                Button(action: { showMenu = true }) {
                    Image(systemName: "slider.horizontal.3").font(.system(size: 18, weight: .bold)).frame(width: 44, height: 44).chip()
                }
            }
            if !game.message.isEmpty {
                Text(game.message)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 14).padding(.vertical, 9)
                    .chip()
                    .transition(.opacity)
            }
            if !game.placed {
                Text("Point at the floor and move the phone slowly")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .padding(10).chip()
            }
            Spacer()
            HStack {
                Circle().fill(game.handTracked ? Color(red: 0.5, green: 0.83, blue: 0.42) : Color.gray).frame(width: 9, height: 9)
                Text(game.handStatus).font(.system(size: 13, weight: .bold, design: .rounded))
            }
            .padding(.horizontal, 12).padding(.vertical, 8).chip()
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 10) {
                Button(action: { game.tossTreat() }) {
                    VStack(spacing: 2) {
                        Text("Treat").font(.system(size: 16, weight: .black, design: .rounded))
                        Text("toss one").font(.system(size: 12, weight: .semibold, design: .rounded)).opacity(0.85)
                    }
                    .frame(maxWidth: .infinity, minHeight: 62)
                    .background(leashRed).foregroundColor(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 20))
                }
                HoldButton(onDown: { game.reelDown() }, onUp: { game.reelUp() }) {
                    VStack(spacing: 2) {
                        Text("Reel").font(.system(size: 16, weight: .black, design: .rounded))
                        Text(game.locked ? "locked · hold in" : "free · tap lock").font(.system(size: 12, weight: .semibold, design: .rounded)).opacity(0.85)
                    }
                    .frame(maxWidth: .infinity, minHeight: 62)
                    .background(game.locked ? sun : moss.opacity(0.75))
                    .foregroundColor(game.locked ? Color(red: 0.14, green: 0.09, blue: 0.04) : cream)
                    .clipShape(RoundedRectangle(cornerRadius: 20))
                }
                Button(action: { game.recenter() }) {
                    VStack(spacing: 2) {
                        Text("Call her").font(.system(size: 16, weight: .black, design: .rounded))
                        Text("bring back").font(.system(size: 12, weight: .semibold, design: .rounded)).opacity(0.85)
                    }
                    .frame(maxWidth: .infinity, minHeight: 62)
                    .background(moss.opacity(0.75)).foregroundColor(cream)
                    .clipShape(RoundedRectangle(cornerRadius: 20))
                }
            }
        }
        .foregroundColor(cream)
        .padding(.horizontal, 10)
        .padding(.top, 6)
        .padding(.bottom, 10)
        .animation(.easeInOut(duration: 0.25), value: game.message)
        .sheet(isPresented: $showMenu) {
            MenuSheet(game: game, close: { showMenu = false })
                .presentationDetents([.medium])
        }
    }
}

struct MenuSheet: View {
    @ObservedObject var game: Game
    let close: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Settings").font(.system(size: 28, weight: .black, design: .rounded))
            Toggle("Sound", isOn: Binding(get: { game.soundOn }, set: { game.setSound($0) }))
                .font(.system(size: 17, weight: .bold, design: .rounded))
            Button(action: close) {
                Text("Back to the walk").font(.system(size: 17, weight: .heavy, design: .rounded))
                    .frame(maxWidth: .infinity, minHeight: 50).background(moss2).clipShape(RoundedRectangle(cornerRadius: 16))
            }
            Button(action: { close(); game.endWalk(reason: "done") }) {
                Text("End walk").font(.system(size: 17, weight: .heavy, design: .rounded))
                    .frame(maxWidth: .infinity, minHeight: 50).background(leashRed).clipShape(RoundedRectangle(cornerRadius: 16))
            }
            Spacer()
        }
        .foregroundColor(cream)
        .padding(24)
        .background(moss.ignoresSafeArea())
    }
}

// MARK: - End

struct EndView: View {
    @ObservedObject var game: Game
    var body: some View {
        VStack {
            Spacer()
            VStack(alignment: .leading, spacing: 14) {
                Text(game.endTitle).font(.system(size: 32, weight: .black, design: .rounded))
                Text(game.endText).font(.system(size: 16, weight: .semibold, design: .rounded)).opacity(0.85)
                HStack(spacing: 8) {
                    Stat(value: "\(game.distance)", label: "metres together")
                    Stat(value: "\(game.moments)", label: "cat moments")
                    Stat(value: "\(game.trust)", label: "final trust")
                }
                Text("Best walk: \(game.best) m").font(.system(size: 13, weight: .bold, design: .rounded)).opacity(0.7)
                Button(action: { game.startWalk() }) {
                    Text("Walk again").font(.system(size: 18, weight: .black, design: .rounded))
                        .frame(maxWidth: .infinity, minHeight: 54).background(leashRed).foregroundColor(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 18))
                }
                Button(action: { game.backToMenu() }) {
                    Text("Pick a cat").font(.system(size: 16, weight: .heavy, design: .rounded))
                        .frame(maxWidth: .infinity, minHeight: 50).background(moss2)
                        .clipShape(RoundedRectangle(cornerRadius: 18))
                }
            }
            .foregroundColor(cream)
            .padding(22)
            .background(moss.opacity(0.94))
            .clipShape(RoundedRectangle(cornerRadius: 28))
            .padding(.horizontal, 10)
            .padding(.bottom, 8)
        }
    }
}

struct Stat: View {
    let value: String
    let label: String
    var body: some View {
        VStack(spacing: 2) {
            Text(value).font(.system(size: 26, weight: .black, design: .rounded))
            Text(label).font(.system(size: 11, weight: .semibold, design: .rounded)).opacity(0.8)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 12)
        .background(moss2).clipShape(RoundedRectangle(cornerRadius: 16))
    }
}

// MARK: - Bits

struct HoldButton<Content: View>: View {
    let onDown: () -> Void
    let onUp: () -> Void
    @ViewBuilder let content: () -> Content
    @State private var down = false

    var body: some View {
        content()
            .scaleEffect(down ? 0.95 : 1)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in if !down { down = true; onDown() } }
                    .onEnded { _ in down = false; onUp() }
            )
    }
}

extension View {
    func chip() -> some View {
        self.background(.ultraThinMaterial)
            .background(Color.black.opacity(0.25))
            .clipShape(RoundedRectangle(cornerRadius: 14))
    }
}
