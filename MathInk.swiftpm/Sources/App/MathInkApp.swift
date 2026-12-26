import SwiftUI

@main
struct MyApp: App {
    init() { UserDefaults.standard.register(defaults:["mathlink.skipVerifier17":true]) }
    var body: some Scene {
        WindowGroup { ContentView() }
    }
}

// MARK: - App content
@MainActor
struct ContentView: View {
    @StateObject private var store = NotebookStore()
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("glass.motion") private var motion = true
    @State private var logoDrawn = false

    var body: some View {
        Group {
            if store.loaded {
                LibraryView().environmentObject(store)
            } else {
                VStack(spacing: 20) {
                    Image(systemName: "function").font(.system(size: 62, weight: .light))
                        .frame(width: 120, height: 120).inkGlass(radius: 36, selected: true)
                        .foregroundStyle(.white).scaleEffect(logoDrawn ? 1 : 0.8)
                    Text("MathLink").font(.largeTitle.bold())
                    ProgressView()
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(uiColor: .systemGroupedBackground))
                    .onAppear { withAnimation(motion && !reduceMotion ? .spring(response: 0.5) : nil) { logoDrawn = true } }
            }
        }
        .tint(Ink.accent)
        .task { store.loadIfNeeded() }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { store.saveNow() }
        }
    }
}

enum Ink {
    static let accent = Color(red: 0.12, green: 0.35, blue: 0.77)
    static let paper = Color(red: 0.992, green: 0.985, blue: 0.963)
}
