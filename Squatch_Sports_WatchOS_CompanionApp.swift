#if os(watchOS)
import SwiftUI

@main
struct SquatchSportsWatchOSCompanionApp: App {
    /// Starts and ends the workout that keeps the app on screen during a 1v1 match (WatchMatchWorkout.swift).
    @WKApplicationDelegateAdaptor(WatchAppDelegate.self) private var appDelegate
    @State private var showSplash = true

    var body: some Scene {
        WindowGroup {
            Group {
                if showSplash {
                    SplashView()
                        .background(Color.white)
                        .environment(\.colorScheme, .light)
                        .transition(.opacity)
                        .task {
                            try? await Task.sleep(for: .seconds(2.8))
                            await MainActor.run {
                                withAnimation(.easeInOut(duration: 0.25)) {
                                    showSplash = false
                                }
                            }
                        }
                } else {
                    ContentView()
                        .environmentObject(WorkoutConnectivity.shared)
                }
            }
            .animation(.easeInOut(duration: 0.25), value: showSplash)
        }
    }
}
#endif

