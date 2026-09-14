import SwiftUI

@main
struct KidneyKindApp: App {
    @State private var state = AppState()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(state)
                .tint(Theme.brand)
        }
    }
}

/// Splash until the stored session is checked, then auth or the main tabs.
struct RootView: View {
    @Environment(AppState.self) private var state

    var body: some View {
        ZStack {
            if !state.authResolved {
                SplashView().transition(.opacity)
            } else if state.isSignedIn {
                MainTabView().transition(.opacity)
            } else {
                AuthView().transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.35), value: state.authResolved)
        .animation(.easeInOut(duration: 0.35), value: state.isSignedIn)
        .onAppear { state.start() }
    }
}

/// Tab order is fixed: Today · Log · Recipes · Profile.
struct MainTabView: View {
    @Environment(AppState.self) private var state

    var body: some View {
        @Bindable var state = state
        TabView(selection: $state.selectedTab) {
            DashboardView()
                .tabItem { Label("Today", systemImage: "chart.pie.fill") }
                .tag(AppTab.dashboard)
            LogView()
                .tabItem { Label("Log", systemImage: "square.and.pencil") }
                .tag(AppTab.log)
            RecipesView()
                .tabItem { Label("Recipes", systemImage: "fork.knife") }
                .tag(AppTab.recipes)
            ProfileView()
                .tabItem { Label("Profile", systemImage: "person.crop.circle") }
                .tag(AppTab.profile)
        }
    }
}

struct SplashView: View {
    var body: some View {
        ZStack {
            ScreenBackground()
            VStack(spacing: 10) {
                Image(systemName: "drop.fill")
                    .font(.system(size: 40))
                    .foregroundStyle(Theme.brand)
                Text("KidneyKind")
                    .font(Theme.display(32))
                    .foregroundStyle(Theme.ink)
            }
        }
    }
}
