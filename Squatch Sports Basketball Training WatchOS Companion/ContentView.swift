import SwiftUI
import WatchKit

// MARK: - Shot Statistics Model

struct PositionStats: Identifiable, Codable {
    let id: UUID
    let position: CourtPosition
    var makes: Int
    var misses: Int
    var swishes: Int
    let timestamp: Date
    
    var totalShots: Int {
        makes + misses + swishes
    }
    
    var makePercentage: Double {
        guard totalShots > 0 else { return 0 }
        return Double(makes + swishes) / Double(totalShots) * 100
    }
    
    var swishPercentage: Double {
        guard totalShots > 0 else { return 0 }
        return Double(swishes) / Double(totalShots) * 100
    }
    
    init(position: CourtPosition) {
        self.id = UUID()
        self.position = position
        self.makes = 0
        self.misses = 0
        self.swishes = 0
        self.timestamp = Date()
    }
    
    mutating func recordShot(_ direction: ShotDirection) {
        switch direction {
        case .make:
            makes += 1
        case .miss:
            misses += 1
        case .swish:
            swishes += 1
        }
    }
}

struct WatchWorkoutSession: Identifiable, Codable {
    let id: UUID
    let startDate: Date
    var endDate: Date?
    var positionStats: [PositionStats]
    var drillName: String?
    
    var totalShots: Int {
        positionStats.reduce(0) { $0 + $1.totalShots }
    }
    
    var totalMakes: Int {
        positionStats.reduce(0) { $0 + $1.makes + $1.swishes }
    }
    
    var totalMisses: Int {
        positionStats.reduce(0) { $0 + $1.misses }
    }
    
    var totalSwishes: Int {
        positionStats.reduce(0) { $0 + $1.swishes }
    }
    
    var overallPercentage: Double {
        guard totalShots > 0 else { return 0 }
        return Double(totalMakes) / Double(totalShots) * 100
    }
    
    init(drillName: String? = nil) {
        self.id = UUID()
        self.startDate = Date()
        self.positionStats = []
        self.drillName = drillName
    }
}

struct ContentView: View {
    @EnvironmentObject var connectivity: WorkoutConnectivity
    @State private var highlightedDirection: ShotDirection?
    @State private var lastShotStatus: ShotDirection?
    @State private var selectedPosition: CourtPosition?
    @State private var shotCount = 0
    @State private var currentSession: WatchWorkoutSession?
    @State private var currentPositionStats: PositionStats?
    @State private var showSummary = false
    @State private var currentDrill: String?
    @State private var drillPositions: [CourtPosition] = []
    @State private var currentPositionIndex = 0

    private let pillWidth: CGFloat = 80
    private let pillHeight: CGFloat = 28

    private let edgeInset: CGFloat = 4
    private let centerPadScale: CGFloat = 0.20
    private let barCornerRadius: CGFloat = 10
    
    // Shots per position - always 5 for consistency
    private let shotsPerPosition: Int = 5

    var body: some View {
        GeometryReader { geometry in
            Group {
                if showSummary {
                    workoutSummaryView
                } else if connectivity.workoutActive {
                    activeWorkoutView(for: geometry)
                } else if let match = connectivity.match {
                    WatchMatchView(match: match)
                } else {
                    waitingView
                }
            }
        }
        .onChange(of: connectivity.workoutActive) { _, newValue in
            if newValue {
                // Reset everything for new workout
                showSummary = false
                currentSession = WatchWorkoutSession(drillName: currentDrill)
                shotCount = 0
                currentPositionStats = nil
                currentPositionIndex = 0
                selectedPosition = nil
                
                // For general workout, immediately create a default position so user can start shooting
                if currentDrill == nil {
                    let defaultPos = CourtPosition(row: 0, column: 0, name: "General", rowPercent: 0.5, columnPercent: 0.5)
                    selectedPosition = defaultPos
                    currentPositionStats = PositionStats(position: defaultPos)
                }
            } else if !showSummary {
                // Workout stopped - show summary if we have any data (only if not already showing)
                if let session = currentSession {
                    var finalSession = session
                    
                    // Save any current position stats that haven't been saved yet
                    if let stats = currentPositionStats, stats.totalShots > 0 {
                        finalSession.positionStats.append(stats)
                    }
                    
                    // Only show summary if there's actual shot data
                    if !finalSession.positionStats.isEmpty {
                        finalSession.endDate = Date()
                        currentSession = finalSession
                        showSummary = true
                    }
                }
            }
        }
        .onChange(of: connectivity.currentDrill) { _, newDrill in
            if let drill = newDrill {
                currentDrill = drill
                drillPositions = CourtPositions.positions(for: drill)
            } else {
                currentDrill = nil
                drillPositions = []
            }
        }
        .onChange(of: connectivity.currentPosition) { _, newPosition in
            if let position = newPosition, connectivity.workoutActive {
                // Drill mode - accept position from iPhone and set it up immediately
                selectedPosition = position
                currentPositionStats = PositionStats(position: position)
                shotCount = 0
            }
        }
        .onReceive(connectivity.shotReceived) { shot in
            // Fires for every shot, including the same code twice in a row (#19).
            guard connectivity.workoutActive else { return }

            // Receive shot from iPhone
            let direction: ShotDirection
            switch shot.value {
            case 0:
                direction = .miss
            case 1:
                direction = .make
            case 2:
                direction = .swish
            default:
                return
            }
            
            // Record the shot
            currentPositionStats?.recordShot(direction)
            lastShotStatus = direction
            shotCount += 1
            
            // Check if position is complete
            if shotCount >= shotsPerPosition {
                handlePositionComplete()
            }
        }
        .overlay {
            WatchCelebrationOverlay(message: connectivity.celebration)
        }
    }

    private func activeWorkoutView(for geometry: GeometryProxy) -> some View {
        return ZStack {
            Color.black.ignoresSafeArea()
            
            // Court image with position marker (always present)
            courtView(for: geometry)

            // Show pills and center pad when we have an active position
            if currentPositionStats != nil {
                // Make — top center
                VStack {
                    edgePill(title: "Make", color: .green, direction: .make)
                        .frame(width: pillWidth, height: pillHeight)
                        .opacity(0.75)
                        .padding(.top, edgeInset)
                    Spacer()
                }

                // Miss — bottom center
                VStack {
                    Spacer()
                    edgePill(title: "Miss", color: .red, direction: .miss)
                        .frame(width: pillWidth, height: pillHeight)
                        .opacity(0.75)
                        .padding(.bottom, edgeInset)
                }

                // Swish — right center
                HStack {
                    Spacer()
                    edgePill(title: "Swish", color: .pink, direction: .swish)
                        .frame(width: pillHeight, height: pillWidth)
                        .opacity(0.75)
                        .padding(.trailing, edgeInset)
                }

                centerPad(for: geometry)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            
            // Live stats indicator - positioned at BOTTOM LEFT corner (lifted up from edge)
            if let stats = currentPositionStats {
                VStack {
                    Spacer()
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            HStack(spacing: 3) {
                                Text("\(stats.makes + stats.swishes)")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(.green)
                                Text("/")
                                    .font(.system(size: 8))
                                    .foregroundStyle(.white.opacity(0.6))
                                Text("\(stats.totalShots)")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(.white)
                            }
                            
                            Text("\(shotsPerPosition - shotCount) left")
                                .font(.system(size: 7))
                                .foregroundStyle(.white.opacity(0.7))
                            
                            if let name = stats.position.name {
                                Text(name)
                                    .font(.system(size: 6))
                                    .foregroundStyle(.white.opacity(0.5))
                                    .lineLimit(1)
                            }
                            
                            if currentDrill != nil, !drillPositions.isEmpty {
                                Text("\(currentPositionIndex + 1)/\(drillPositions.count)")
                                    .font(.system(size: 6))
                                    .foregroundStyle(.white.opacity(0.5))
                            }
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 4)
                        .background(
                            RoundedRectangle(cornerRadius: 6)
                                .fill(Color.black.opacity(0.4))
                        )
                        .padding(.leading, 6)
                        .padding(.bottom, 12) // Lifted from 6 to 12
                        
                        Spacer()
                    }
                }
            }
        }
        // Swipes can start anywhere on the screen. Only starting on the small
        // center pad was too hard to hit with a finger on a real watch.
        .simultaneousGesture(
            centerSwipeGesture(),
            including: currentPositionStats != nil ? .all : .subviews
        )
        .ignoresSafeArea()
    }

    private var waitingView: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if let stats = connectivity.stats {
                ScrollView {
                    VStack(spacing: 8) {
                        WatchStatsPanel(stats: stats)

                        Text("Start a workout on your iPhone")
                            .font(.system(size: 9))
                            .multilineTextAlignment(.center)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 12)
                }
            } else {
                waitingMessage
            }
        }
    }

    private var waitingMessage: some View {
        ZStack {
            VStack(spacing: 8) {
                Image(systemName: "iphone.radiowaves.left.and.right")
                    .font(.title3)
                    .foregroundStyle(.white.opacity(0.8))

                Text("Waiting for workout")
                    .font(.headline)

                Text("Start a session on iPhone to enable shot logging.")
                    .font(.caption2)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 18)
        }
    }

    private func centerPad(for geometry: GeometryProxy) -> some View {
        let size = min(geometry.size.width, geometry.size.height) * centerPadScale

        return ZStack {
            Circle()
                .fill(Color.white.opacity(0.08))
            Circle()
                .stroke(borderColor, lineWidth: 1.5)
            Image(systemName: "hand.draw")
                .font(.title3)
                .foregroundStyle(.white.opacity(0.85))
        }
        .frame(width: size, height: size)
    }

    private func edgePill(
        title: String,
        color: Color,
        direction: ShotDirection
    ) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: barCornerRadius, style: .continuous)
                .fill(color.opacity(highlightedDirection == direction ? 0.9 : 0.6))
                .overlay(
                    RoundedRectangle(cornerRadius: barCornerRadius, style: .continuous)
                        .stroke(color.opacity(0.8), lineWidth: 1.5)
                )

            Text(title)
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(.white.opacity(0.95))
                .lineLimit(1)
                .rotationEffect(direction == .swish ? .degrees(-90) : .zero)
        }
    }

    private func centerSwipeGesture() -> some Gesture {
        DragGesture(minimumDistance: 18, coordinateSpace: .local)
            .onChanged { value in
                highlightedDirection = resolvedDirection(for: value.translation)
            }
            .onEnded { value in
                let direction = resolvedDirection(for: value.translation)
                highlightedDirection = nil

                guard let direction else { return }
                
                // Record the shot in current position stats
                currentPositionStats?.recordShot(direction)
                
                // Send to phone
                connectivity.sendValueToPhone(direction.rawValue)
                lastShotStatus = direction
                
                // Increment shot count
                shotCount += 1
                
                // Check if position is complete
                if shotCount >= shotsPerPosition {
                    handlePositionComplete()
                }
            }
    }
    
    private func handlePositionComplete() {
        // Save current position stats to session
        if let stats = currentPositionStats {
            currentSession?.positionStats.append(stats)
        }
        
        // Check if this is a drill with multiple positions
        if currentDrill != nil, !drillPositions.isEmpty {
            currentPositionIndex += 1
            
            // Check if drill is complete
            if currentPositionIndex >= drillPositions.count {
                // Drill complete - finalize and show summary
                if var session = currentSession {
                    session.endDate = Date()
                    currentSession = session
                }
                
                // Show summary immediately
                showSummary = true
                selectedPosition = nil
                currentPositionStats = nil
            } else {
                // Move to next position automatically
                let nextPosition = drillPositions[currentPositionIndex]
                selectedPosition = nextPosition
                currentPositionStats = PositionStats(position: nextPosition)
                shotCount = 0
                connectivity.sendPositionUpdate(nextPosition)
            }
        } else {
            // General workout - reset for next set of 5 shots
            shotCount = 0
            // Keep same position, just reset stats
            if let currentPos = selectedPosition {
                currentPositionStats = PositionStats(position: currentPos)
            }
        }
    }

    private func resolvedDirection(for translation: CGSize) -> ShotDirection? {
        let horizontal = translation.width
        let vertical = translation.height
        let threshold: CGFloat = 24

        if abs(horizontal) < threshold, abs(vertical) < threshold {
            return nil
        }

        if abs(vertical) >= abs(horizontal) {
            return vertical < 0 ? .make : .miss
        }

        if horizontal > 0 {
            return .swish
        }

        return nil
    }

    private var borderColor: Color {
        lastShotStatus?.color.opacity(0.9) ?? .white.opacity(0.18)
    }
    
    // MARK: - Workout Summary View
    
    private var workoutSummaryView: some View {
        ScrollView {
            VStack(spacing: 8) {
                // Header
                VStack(spacing: 2) {
                    Text(currentSession?.drillName ?? "Workout")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                    
                    Text("Complete!")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)

                    if let stats = connectivity.stats, stats.currentStreak > 0 {
                        Text("🔥 \(stats.currentStreak)-day streak")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Color.watchStreakOrange)
                    }
                }
                .padding(.top, 4)
                
                if let session = currentSession {
                    // Overall Stats
                    HStack(spacing: 12) {
                        VStack(spacing: 1) {
                            Text("\(session.totalMakes)")
                                .font(.system(size: 20, weight: .bold))
                                .foregroundStyle(.green)
                            Text("Makes")
                                .font(.system(size: 8))
                                .foregroundStyle(.secondary)
                        }
                        
                        VStack(spacing: 1) {
                            Text("\(session.totalMisses)")
                                .font(.system(size: 20, weight: .bold))
                                .foregroundStyle(.red)
                            Text("Misses")
                                .font(.system(size: 8))
                                .foregroundStyle(.secondary)
                        }
                        
                        VStack(spacing: 1) {
                            Text("\(session.totalSwishes)")
                                .font(.system(size: 20, weight: .bold))
                                .foregroundStyle(.pink)
                            Text("Swish")
                                .font(.system(size: 8))
                                .foregroundStyle(.secondary)
                        }
                        
                        VStack(spacing: 1) {
                            Text("\(Int(session.overallPercentage))%")
                                .font(.system(size: 20, weight: .bold))
                                .foregroundStyle(.blue)
                            Text("FG%")
                                .font(.system(size: 8))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 6)
                    
                    // Total shots
                    Text("\(session.totalShots) total shots")
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                    
                    Divider()
                        .padding(.vertical, 2)
                    
                    // Position breakdown
                    if !session.positionStats.isEmpty {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("By Position")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 8)
                            
                            ForEach(Array(session.positionStats.enumerated()), id: \.element.id) { index, stats in
                                compactStatCard(stats: stats, number: index + 1)
                            }
                        }
                    }
                }
                
                // Dismiss button
                Button {
                    showSummary = false
                    currentSession = nil
                    currentPositionStats = nil
                    selectedPosition = nil
                    shotCount = 0
                    currentPositionIndex = 0
                    currentDrill = nil
                    drillPositions = []
                    
                    // Signal to iPhone that watch is done viewing summary
                    connectivity.sendWorkoutStopped()
                } label: {
                    Text("Done")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 6)
                                .fill(Color.blue)
                        )
                }
                .padding(.horizontal, 12)
                .padding(.top, 4)
                .padding(.bottom, 4)
            }
        }
        .background(Color.black)
    }
    
    private func compactStatCard(stats: PositionStats, number: Int) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(stats.position.name ?? "Spot \(number)")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white)
                Spacer()
                Text("\(Int(stats.makePercentage))%")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(stats.makePercentage >= 60 ? .green : .orange)
            }
            
            HStack(spacing: 8) {
                Label("\(stats.makes)", systemImage: "checkmark.circle.fill")
                    .font(.system(size: 9))
                    .foregroundStyle(.green)
                
                Label("\(stats.swishes)", systemImage: "sparkles")
                    .font(.system(size: 9))
                    .foregroundStyle(.pink)
                
                Label("\(stats.misses)", systemImage: "xmark.circle.fill")
                    .font(.system(size: 9))
                    .foregroundStyle(.red)
                
                Spacer()
                
                Text("\(stats.totalShots) shots")
                    .font(.system(size: 8))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(Color.white.opacity(0.1))
        )
        .padding(.horizontal, 8)
    }
    
    // MARK: - Court Position Display
    
    private func courtView(for geometry: GeometryProxy) -> some View {
        GeometryReader { courtGeo in
            ZStack {
                // Lightweight court diagram drawn with SwiftUI
                SimplifiedCourtView()
                
                // Position marker
                if let position = selectedPosition {
                    PositionMarker()
                        .position(
                            x: courtGeo.size.width * position.columnPercent,
                            y: courtGeo.size.height * position.rowPercent
                        )
                }
            }
            .contentShape(Rectangle())
            .highPriorityGesture(
                TapGesture()
                    .onEnded { _ in
                        // Get tap location using DragGesture with 0 distance
                    }
            )
            .simultaneousGesture(
                DragGesture(minimumDistance: 0)
                    .onEnded { value in
                        // ONLY allow tapping for general workout (drills are unaffected)
                        guard connectivity.workoutActive else { return }
                        guard currentDrill == nil else { return }
                        // A swipe logs a shot, so only a tap should move the marker.
                        guard hypot(value.translation.width, value.translation.height) < 18 else { return }

                        let tapX = value.location.x / courtGeo.size.width
                        let tapY = value.location.y / courtGeo.size.height
                        
                        let position = CourtPosition(
                            row: 0,
                            column: 0,
                            name: nil,
                            rowPercent: tapY,
                            columnPercent: tapX
                        )
                        
                        selectedPosition = position
                        
                        // Only create new stats if we don't have one yet
                        if currentPositionStats == nil {
                            currentPositionStats = PositionStats(position: position)
                            shotCount = 0
                        }
                        
                        // Send to iPhone
                        connectivity.sendPositionUpdate(position)
                    }
            )
        }
    }
}

// MARK: - Position Marker View (Compact for small watch screen)

private struct PositionMarker: View {
    private let size: CGFloat = 24
    
    var body: some View {
        ZStack {
            // Outer circle with glow
            Circle()
                .fill(Color.blue.opacity(0.3))
                .frame(width: size + 4, height: size + 4)
                .blur(radius: 2)
            
            // Main outer circle
            Circle()
                .stroke(Color.blue, lineWidth: 2.5)
                .frame(width: size, height: size)
            
            // Center dot for precision
            Circle()
                .fill(Color.blue)
                .frame(width: 6, height: 6)
        }
    }
}

// MARK: - Gamification (streak, goals, level, celebrations)
// Mirrors android/wear/.../GamificationUi.kt.

extension Color {
    static let watchStreakOrange = Color(red: 1.0, green: 0.584, blue: 0.0)
    static let watchGoalGreen = Color(red: 0.204, green: 0.78, blue: 0.349)
}

/// Streak, level, and goal rings shown on the watch while waiting for a workout.
private struct WatchStatsPanel: View {
    let stats: WatchStats

    @State private var flameScale: CGFloat = 1

    private var active: Bool { stats.currentStreak > 0 }

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 4) {
                Text("🔥")
                    .font(.system(size: 22))
                    .scaleEffect(flameScale)
                    .grayscale(active ? 0 : 1)
                    .opacity(active ? 1 : 0.5)

                Text("\(stats.currentStreak)")
                    .font(.system(size: 26, weight: .black))
                    .foregroundStyle(active ? Color.watchStreakOrange : .white)
            }

            Text("day streak • best \(stats.bestStreak)")
                .font(.system(size: 10))
                .foregroundStyle(.white.opacity(0.7))

            Text(statusText)
                .font(.system(size: 9))
                .foregroundStyle(stats.trainedToday ? Color.watchGoalGreen : .white.opacity(0.55))

            Text("Level \(stats.level) • \(stats.xpInCurrentLevel)/100 XP")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.blue)

            HStack(spacing: 10) {
                ForEach(stats.goals.filter { $0.type != .targetFG }, id: \.type) { goal in
                    VStack(spacing: 2) {
                        WatchGoalRing(goal: goal, size: 34)
                        Text(goal.type.ringLabel)
                            .font(.system(size: 8))
                            .foregroundStyle(.white.opacity(0.7))
                    }
                }
            }
            .padding(.top, 6)
        }
        .task(id: active) {
            // Pulse a few times, then stop: endless animations drain the battery.
            guard active else { return }
            for _ in 0..<3 {
                withAnimation(.easeInOut(duration: 0.35)) { flameScale = 1.15 }
                try? await Task.sleep(for: .milliseconds(350))
                withAnimation(.easeInOut(duration: 0.35)) { flameScale = 1 }
                try? await Task.sleep(for: .milliseconds(350))
            }
        }
    }

    private var statusText: String {
        if !active { return "Log a workout to start one" }
        return stats.trainedToday ? "Streak is safe today" : "Train today to keep it going"
    }
}

private struct WatchGoalRing: View {
    let goal: GoalProgress
    let size: CGFloat

    @State private var animatedFraction: Double = 0

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.15), lineWidth: 4)
            Circle()
                .trim(from: 0, to: animatedFraction)
                .stroke(
                    goal.isComplete ? Color.watchGoalGreen : Color.watchStreakOrange,
                    style: StrokeStyle(lineWidth: 4, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
            Text(goal.isComplete ? "✓" : "\(Int(goal.fraction * 100))%")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(goal.isComplete ? Color.watchGoalGreen : .white)
        }
        .frame(width: size, height: size)
        .onAppear {
            withAnimation(.easeOut(duration: 0.9)) { animatedFraction = goal.fraction }
        }
        .onChange(of: goal.fraction) { _, newValue in
            withAnimation(.easeOut(duration: 0.9)) { animatedFraction = newValue }
        }
    }
}

/// Full-screen celebration mirrored from the iPhone. Vibrates on arrival; tap or wait to dismiss.
private struct WatchCelebrationOverlay: View {
    let message: CelebrationMessage?

    @State private var visibleID: UUID?

    var body: some View {
        ZStack {
            if let message, visibleID == message.id {
                Color.black
                    .ignoresSafeArea()

                VStack(spacing: 2) {
                    Text(message.emoji)
                        .font(.system(size: 34))
                    Text(message.headline)
                        .font(.system(size: 28, weight: .black))
                        .foregroundStyle(Color.watchStreakOrange)
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                    Text(message.caption)
                        .font(.system(size: 11, weight: .semibold))
                    Text(message.title)
                        .font(.system(size: 12, weight: .bold))
                        .multilineTextAlignment(.center)
                        .padding(.top, 4)
                    Text(message.subtitle)
                        .font(.system(size: 9))
                        .foregroundStyle(.white.opacity(0.65))
                        .multilineTextAlignment(.center)
                        .lineLimit(3)
                }
                .padding(.horizontal, 16)
                .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.45, dampingFraction: 0.6), value: visibleID)
        .contentShape(Rectangle())
        .allowsHitTesting(visibleID != nil)
        .onTapGesture { visibleID = nil }
        .task(id: message?.id) {
            guard let id = message?.id else { return }
            visibleID = id
            WKInterfaceDevice.current().play(.success)
            try? await Task.sleep(for: .milliseconds(3500))
            if !Task.isCancelled, visibleID == id {
                visibleID = nil
            }
        }
    }
}

// MARK: - 1v1 Match (watch scorekeeping)
// The iPhone keeps the match and rules; the watch sends plays and shows the iPhone's scoreboard.
// Page 1 logs your plays, swipe up for page 2 to log your opponent's.

extension PlayerSide {
    /// Same red and blue as the iPhone match screen.
    var color: Color {
        switch self {
        case .red: Color(red: 0.91, green: 0.22, blue: 0.27)
        case .blue: Color(red: 0.16, green: 0.47, blue: 0.96)
        }
    }
}

private struct WatchMatchView: View {
    let match: WatchMatchSnapshot
    @EnvironmentObject var connectivity: WorkoutConnectivity

    var body: some View {
        Group {
            if let winner = match.winner {
                WatchMatchOverView(match: match, winner: winner, send: send) {
                    connectivity.clearFinishedMatch()
                }
            } else {
                TabView {
                    WatchSidePage(match: match, side: match.userSide, phoneReachable: connectivity.isCounterpartReachable, send: send)
                    WatchSidePage(match: match, side: match.userSide.opponent, phoneReachable: connectivity.isCounterpartReachable, send: send)
                }
                .tabViewStyle(.verticalPage)
            }
        }
        .background(Color.black)
    }

    private func send(_ action: WatchMatchCommand.Action) {
        connectivity.sendMatchCommand(WatchMatchCommand(matchID: match.matchID, action: action))
        WKInterfaceDevice.current().play(.click)
    }
}

/// Buttons for one player: +1/+2 (or +2/+3), Miss, Foul, and Turnover.
private struct WatchSidePage: View {
    let match: WatchMatchSnapshot
    let side: PlayerSide
    let phoneReachable: Bool
    let send: (WatchMatchCommand.Action) -> Void

    private var isUser: Bool { side == match.userSide }
    private var hasPossession: Bool { match.possession == side }
    private var canControlSide: Bool { !match.isNearbyMatch || isUser }

    var body: some View {
        VStack(spacing: 5) {
            WatchMatchScoreboard(match: match) {
                send(.undo)
            }

            HStack(spacing: 4) {
                Circle()
                    .fill(side.color)
                    .frame(width: 7, height: 7)

                Text(
                    isUser
                        ? "Your plays"
                        : (match.isNearbyMatch ? "\(match.opponentName) — view only" : "\(match.opponentName)'s plays")
                )
                    .font(.system(size: 11, weight: .semibold))
                    .lineLimit(1)

                Spacer()

                if isUser {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
            }

            HStack(spacing: 6) {
                scoreButton(match.scoring.insidePoints)
                scoreButton(match.scoring.outsidePoints)
            }

            HStack(spacing: 4) {
                smallButton(
                    "Miss",
                    systemImage: "arrow.left.arrow.right",
                    enabled: canControlSide && hasPossession
                ) {
                    send(.record(.possession(side.opponent)))
                }

                smallButton(
                    "Foul",
                    systemImage: "hand.raised.fill",
                    enabled: canControlSide && !hasPossession
                ) {
                    send(.record(.foul(side)))
                }

                smallButton(
                    "TO",
                    systemImage: "arrow.uturn.left",
                    enabled: canControlSide && hasPossession
                ) {
                    send(.record(.turnover(side)))
                }
            }

            Text(
                (!match.isNearbyMatch || isUser)
                    ? (phoneReachable
                        ? (match.lastPlay ?? "Log your first play")
                        : "iPhone not connected. Plays will sync.")
                    : "Opponent actions must be logged on their device."
            )
            .font(.system(size: 9))
            .foregroundStyle(
                (!match.isNearbyMatch || isUser)
                    ? (phoneReachable ? Color.secondary : Color.orange)
                    : Color.secondary
            )
            .lineLimit(1)
            .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 4)
        .opacity(canControlSide ? 1 : 0.45)
    }

    private func scoreButton(_ points: Int) -> some View {
        let enabled = canControlSide && hasPossession

        return Button {
            send(.record(.score(side, points: points)))
        } label: {
            Text("+\(points)")
                .font(.system(size: 24, weight: .black, design: .rounded))
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(side.color.gradient, in: RoundedRectangle(cornerRadius: 12))
                .foregroundStyle(.white)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.35)
        .accessibilityLabel("\(match.name(for: side)) plus \(points)")
    }

    private func smallButton(
        _ title: String,
        systemImage: String,
        enabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 1) {
                Image(systemName: systemImage)
                    .font(.system(size: 11))

                Text(title)
                    .font(.system(size: 9, weight: .semibold))
            }
            .frame(maxWidth: .infinity, minHeight: 34)
            .background(side.color.opacity(0.28), in: RoundedRectangle(cornerRadius: 9))
            .foregroundStyle(.white)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.35)
        .accessibilityLabel("\(match.name(for: side)) \(title == "TO" ? "turnover" : title.lowercased())")
    }
}


/// Red vs Blue scores with fouls and a ball next to whoever has it.
private struct WatchMatchScoreboard: View {
    let match: WatchMatchSnapshot
    let onUndo: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            Button(action: onUndo) {
                Image(systemName: "arrow.uturn.backward")
                    .font(.system(size: 11, weight: .bold))
                    .frame(width: 24, height: 24)
                    .background(.white.opacity(0.15), in: Circle())
            }
            .buttonStyle(.plain)
            .disabled(!match.canUndo)
            .opacity(match.canUndo ? 1 : 0.4)
            .accessibilityLabel("Undo last play")

            scorePanel(.red)
            scorePanel(.blue)
        }
    }

    private func scorePanel(_ side: PlayerSide) -> some View {
        let hasBall = match.possession == side

        return VStack(spacing: 0) {
            HStack(spacing: 2) {
                Text(match.name(for: side))
                    .font(.system(size: 9, weight: .semibold))
                    .lineLimit(1)
                if hasBall {
                    Text("🏀")
                        .font(.system(size: 8))
                }
            }
            Text("\(match.points(for: side))")
                .font(.system(size: 22, weight: .black, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText(value: Double(match.points(for: side))))
            Text("Fouls \(match.fouls(for: side))")
                .font(.system(size: 8))
                .foregroundStyle(.white.opacity(0.8))
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 3)
        .background(side.color.gradient.opacity(hasBall ? 1 : 0.55), in: RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).stroke(.white.opacity(hasBall ? 0.8 : 0), lineWidth: 1.5))
        .animation(.easeInOut(duration: 0.2), value: match.points(for: side))
        .accessibilityElement(children: .combine)
    }
}

/// Final score with Save (saves the game on the iPhone) and Undo for a mistaken last play.
private struct WatchMatchOverView: View {
    let match: WatchMatchSnapshot
    let winner: PlayerSide
    let send: (WatchMatchCommand.Action) -> Void
    let onDone: () -> Void

    private var userWon: Bool { winner == match.userSide }

    var body: some View {
        ScrollView {
            VStack(spacing: 6) {
                Text(userWon ? "🏆" : "💪")
                    .font(.system(size: 30))
                Text(userWon ? "You win!" : "\(match.name(for: winner)) wins!")
                    .font(.system(size: 18, weight: .black))
                    .foregroundStyle(winner.color)
                    .multilineTextAlignment(.center)
                Text("\(match.points(for: winner)) – \(match.points(for: winner.opponent))")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .monospacedDigit()

                Button {
                    send(.finish)
                    onDone()
                } label: {
                    Text("Save Match")
                        .font(.system(size: 13, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(winner.color.gradient, in: RoundedRectangle(cornerRadius: 10))
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)

                Button("Undo last play") {
                    send(.undo)
                }
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 8)
        }
        .onAppear {
            WKInterfaceDevice.current().play(userWon ? .success : .notification)
        }
    }
}

enum ShotDirection: Int {
    case miss = 0
    case make = 1
    case swish = 2

    var color: Color {
        switch self {
        case .miss:
            .red
        case .make:
            .green
        case .swish:
            .pink
        }
    }
}

#Preview {
    let connectivity = WorkoutConnectivity.shared
    connectivity.workoutActive = true
    return ContentView().environmentObject(connectivity)
}
