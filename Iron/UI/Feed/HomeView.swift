//
//  HomeView.swift
//  Iron
//

import SwiftUI
import CoreData
import MuscleMap
import WorkoutDataKit

extension WorkoutRoutine {
    var routineExercises: [WorkoutRoutineExercise] {
        workoutRoutineExercises?.array as? [WorkoutRoutineExercise] ?? []
    }
    
    var numberOfSets: Int {
        routineExercises.reduce(0) { $0 + ($1.workoutRoutineSets?.count ?? 0) }
    }
    
    /// the primary muscles of the exercises, in order and without duplicates
    func muscles(in exercises: [Exercise]) -> [(muscle: Muscle, title: String, exercises: Int)] {
        var result = [(muscle: Muscle, title: String, exercises: Int)]()
        for routineExercise in routineExercises {
            guard let name = routineExercise.exercise(in: exercises)?.primaryMuscle.first, let muscle = Exercise.bodyMapMuscle(for: name) else { continue }
            if let index = result.firstIndex(where: { $0.muscle == muscle }) {
                result[index].exercises += 1
            } else {
                result.append((muscle, (Exercise.commonMuscleName(for: name) ?? name).capitalized.localized, 1))
            }
        }
        return result
    }
}

struct HomeView: View {
    @Environment(\.managedObjectContext) var managedObjectContext
    @EnvironmentObject var exerciseStore: ExerciseStore
    @EnvironmentObject var settingsStore: SettingsStore
    
    @FetchRequest(fetchRequest: ActivityCalendarView.fetchRequest) var workoutHistory
    @FetchRequest(fetchRequest: Workout.currentWorkoutFetchRequest) var currentWorkouts
    @FetchRequest(fetchRequest: StartWorkoutView.fetchRequest) var workoutPlans
    
    @AppStorage("yearlyWorkoutGoal") private var goal = 100
    
    private enum Destination: Hashable {
        case preview(WorkoutRoutine)
    }
    
    /// the screens of the original app, they bring their own navigation
    private enum SheetType: Identifiable {
        case history, exercises, plans, feed
        var id: Self { self }
    }
    
    @State private var sheet: SheetType?
    
    @State private var path = [Destination]()
    @State private var showWorkout = false
    @State private var showGoalEditor = false
    
    @AppStorage(AppCalendar.firstWeekdayKey) private var firstWeekday = 0 // redraws the week when it changes
    private var calendar: Calendar { AppCalendar.current }
    
    private var routines: [WorkoutRoutine] {
        workoutPlans.flatMap { $0.workoutRoutines?.array as? [WorkoutRoutine] ?? [] }
    }
    
    /// the routine planned for today, or the one that follows the last workout
    private var nextRoutine: WorkoutRoutine? {
        if let planned = routines.first(where: { $0.isPlanned(on: Date()) }) { return planned }
        guard !routines.isEmpty else { return nil }
        if let last = workoutHistory.first?.workoutRoutine, let index = routines.firstIndex(of: last) {
            return routines[(index + 1) % routines.count]
        }
        return routines.first
    }
    
    // MARK: Week
    
    private var week: [Date] {
        let today = calendar.startOfDay(for: Date())
        let start = calendar.dateInterval(of: .weekOfYear, for: today)?.start ?? today
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    }
    
    private func hasWorkout(on day: Date) -> Bool {
        workoutHistory.contains { calendar.isDate($0.safeStart, inSameDayAs: day) } || routines.contains { $0.isPlanned(on: day) } && day >= calendar.startOfDay(for: Date())
    }
    
    private var weekStrip: some View {
        HStack(spacing: 0) {
            ForEach(week, id: \.self) { day in
                let isToday = calendar.isDateInToday(day)
                VStack(spacing: 2) {
                    Text(day.formatted(.dateTime.weekday(.abbreviated)).capitalized)
                        .font(isToday ? .caption.weight(.semibold) : .caption)
                        .foregroundColor(isToday ? DS.ink : DS.sub)
                    Text("\(calendar.component(.day, from: day))")
                        .font(isToday ? .title3.weight(.semibold) : .title3)
                        .foregroundColor(isToday ? DS.ink : DS.sub)
                    Circle()
                        .fill(hasWorkout(on: day) ? DS.accent : Color.clear)
                        .frame(width: 5, height: 5)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, 8)
        .padding(.top, 4)
        .padding(.bottom, 10)
    }
    
    // MARK: Cards
    
    @ViewBuilder
    private var todayCard: some View {
        if let routine = nextRoutine {
            let muscles = routine.muscles(in: exerciseStore.exercises)
            Button {
                path.append(.preview(routine))
            } label: {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(muscles.isEmpty ? routine.displayTitle : muscles.map { $0.title }.joined(separator: ", "))
                            .font(.headline)
                            .foregroundColor(DS.ink)
                            .lineLimit(1)
                        Spacer()
                        Image(systemName: "ellipsis").foregroundColor(DS.sub)
                    }
                    Text(Plural.exercises(routine.routineExercises.count) + "  •  " + Plural.sets(routine.numberOfSets))
                        .font(.caption)
                        .foregroundColor(DS.sub)
                    HStack(spacing: -4) {
                        ForEach(muscles.prefix(6), id: \.muscle) { entry in
                            MuscleTile(muscle: entry.muscle, size: 28)
                        }
                    }
                }
                .dsCard()
            }
            .buttonStyle(.plain)
        } else {
            VStack(alignment: .leading, spacing: 10) {
                Text("No Workout Plan Yet").font(.headline).foregroundColor(DS.ink)
                Text("Create a plan or start an empty workout.").font(.caption).foregroundColor(DS.sub)
                HStack {
                    Button { sheet = .plans } label: { DSChip(text: "Plans".localized, font: .footnote, background: DS.accentTint) }
                    Button { startEmptyWorkout() } label: { DSChip(text: "Start Workout".localized, font: .footnote, background: DS.accentTint) }
                }
                .buttonStyle(.plain)
            }
            .dsCard()
        }
    }
    
    private var workoutsThisYear: Int {
        let year = calendar.component(.year, from: Date())
        return workoutHistory.filter { calendar.component(.year, from: $0.safeStart) == year }.count
    }
    
    private var endOfYear: Date {
        calendar.date(from: DateComponents(year: calendar.component(.year, from: Date()), month: 12, day: 31)) ?? Date()
    }
    
    private var goalCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text("\(workoutsThisYear)").font(.title2.weight(.bold)).foregroundColor(DS.ink)
                    Text(String(format: "/%lld workouts".localized, goal)).font(.callout).foregroundColor(DS.sub)
                }
                .onTapGesture { showGoalEditor = true }
                Spacer()
                Button { sheet = .history } label: {
                    DSChip(text: "All".localized, font: .footnote, background: DS.accentTint)
                }
                .buttonStyle(.plain)
            }
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(DS.chip)
                    Capsule().fill(DS.accent).frame(width: geometry.size.width * min(Double(workoutsThisYear) / Double(max(goal, 1)), 1))
                }
            }
            .frame(height: 4)
            .padding(.horizontal, 12)
            .padding(.vertical, 20)
            HStack {
                Text(String(format: "Until %@".localized, endOfYear.formatted(.dateTime.day().month(.abbreviated))))
                Spacer()
                Text(String(format: "%lld days left".localized, max(calendar.dateComponents([.day], from: calendar.startOfDay(for: Date()), to: endOfYear).day ?? 0, 0)))
            }
            .font(.footnote)
            .foregroundColor(DS.sub)
        }
        .dsCard()
        .alert("Workouts This Year", isPresented: $showGoalEditor) {
            TextField("Goal", value: $goal, format: .number).keyboardType(.numberPad)
            Button("Done") { goal = min(max(goal, 1), 999) }
        }
    }
    
    private struct MuscleEntry: Identifiable {
        let muscle: Muscle
        let title: String
        var exercises: Int
        var lastTrained: Date
        var id: Muscle { muscle }
        var recovery: Double { min(max(Date().timeIntervalSince(lastTrained) / (72 * 60 * 60), 0), 1) }
    }
    
    /// the muscles trained in the last two weeks
    private var muscleEntries: [MuscleEntry] {
        let cutoff = Date().addingTimeInterval(-14 * 24 * 60 * 60)
        var order = [Muscle](); var entries = [Muscle: MuscleEntry]()
        for workout in workoutHistory where workout.safeStart >= cutoff {
            for case let workoutExercise as WorkoutExercise in workout.workoutExercises ?? [] {
                guard let name = workoutExercise.exercise(in: exerciseStore.exercises)?.primaryMuscle.first, let muscle = Exercise.bodyMapMuscle(for: name) else { continue }
                if var entry = entries[muscle] {
                    entry.exercises += 1; entry.lastTrained = max(entry.lastTrained, workout.safeEnd); entries[muscle] = entry
                } else {
                    order.append(muscle)
                    entries[muscle] = MuscleEntry(muscle: muscle, title: (Exercise.commonMuscleName(for: name) ?? name).capitalized.localized, exercises: 1, lastTrained: workout.safeEnd)
                }
            }
        }
        return order.compactMap { entries[$0] }
    }
    
    @ViewBuilder
    private func targetMusclesCard(_ entries: [MuscleEntry]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Target Muscles").font(.headline).foregroundColor(DS.ink)
                Spacer()
                Button { sheet = .plans } label: {
                    DSDot(size: 28) { Image(systemName: "pencil").font(.footnote).foregroundColor(DS.sub) }
                }
                .buttonStyle(.plain)
            }
            if entries.isEmpty {
                Text("Muscles trained in the last 14 days.").font(.footnote).foregroundColor(DS.sub)
            } else {
                HStack(alignment: .top, spacing: 6) {
                    ForEach(entries.prefix(4)) { entry in
                        VStack(spacing: 2) {
                            MuscleTile(muscle: entry.muscle, size: 78, cornerRadius: 14)
                                .frame(maxWidth: .infinity)
                            Text(entry.title).font(.footnote.weight(.semibold)).foregroundColor(DS.ink).lineLimit(1).padding(.top, 2)
                            Text(Plural.exercises(entry.exercises)).font(.caption2).foregroundColor(DS.sub).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
            DSDivider()
            Button { sheet = .plans } label: {
                HStack(spacing: 6) {
                    Text("Training Plan Parameters").font(.subheadline).foregroundColor(DS.ink)
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundColor(DS.sub)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.plain)
        }
        .dsCard()
    }
    
    private func recoveryCard(_ entries: [MuscleEntry]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Muscle Recovery").font(.headline).foregroundColor(DS.ink)
            ForEach(entries.sorted { $0.recovery < $1.recovery }) { entry in
                HStack(spacing: 12) {
                    MuscleTile(muscle: entry.muscle, size: 36)
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(entry.title).font(.subheadline).foregroundColor(DS.ink)
                            Spacer()
                            Text("\(Int((entry.recovery * 100).rounded()))%").font(.subheadline.monospacedDigit()).foregroundColor(entry.recovery >= 1 ? DS.green : DS.sub)
                        }
                        GeometryReader { geometry in
                            ZStack(alignment: .leading) {
                                Capsule().fill(DS.chip)
                                Capsule().fill(entry.recovery >= 1 ? DS.green : DS.accent).frame(width: geometry.size.width * entry.recovery)
                            }
                        }
                        .frame(height: 4)
                    }
                }
            }
        }
        .dsCard()
    }
    
    // MARK: Workout
    
    private func startEmptyWorkout() {
        Workout.create(context: managedObjectContext).startUnlessInProgress()
    }
    
    @ViewBuilder
    private var workoutInProgress: some View {
        if let workout = currentWorkouts.first {
            Button { showWorkout = true } label: {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Workout in Progress").font(.caption2.weight(.semibold)).textCase(.uppercase).foregroundColor(DS.ink)
                        Text(workout.displayTitle(in: exerciseStore.exercises)).font(.subheadline.weight(.semibold)).foregroundColor(DS.ink).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    TimelineView(.periodic(from: .now, by: 1)) { _ in
                        DSDot(size: 36, background: DS.accentTint) {
                            Text(Self.shortDuration(workout.safeDuration)).font(.caption2.weight(.semibold).monospacedDigit()).foregroundColor(DS.ink).minimumScaleFactor(0.6)
                        }
                    }
                }
                .padding(.leading, 18).padding(.trailing, 8).padding(.vertical, 8)
                .background(DS.chip, in: Capsule())
                .overlay(Capsule().stroke(DS.line))
                .padding(.horizontal, 40)
                .padding(.bottom, 8)
            }
            .buttonStyle(.plain)
        }
    }
    
    static func shortDuration(_ duration: TimeInterval) -> String {
        let minutes = Int(duration) / 60
        return minutes >= 60 ? String(format: "%d:%02d", minutes / 60, minutes % 60) : String(format: "%d:%02d", minutes, Int(duration) % 60)
    }
    
    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(spacing: 10) {
                    HStack(spacing: 8) {
                        Menu {
                            Button("History", systemImage: "clock") { sheet = .history }
                            Button("Exercises", systemImage: "tray.full") { sheet = .exercises }
                            Button("Workout Plans", systemImage: "list.bullet.rectangle") { sheet = .plans }
                            Button("Statistics", systemImage: "chart.bar") { sheet = .feed }
                            Button("Start Workout", systemImage: "plus") { startEmptyWorkout() }
                        } label: {
                            HStack(spacing: 8) {
                                Text("My Workouts").font(.largeTitle.bold()).foregroundColor(DS.ink)
                                Image(systemName: "chevron.down").font(.system(size: 17, weight: .medium)).foregroundColor(DS.sub)
                            }
                        }
                        Spacer()
                    }
                    .padding(.top, 8)
                    
                    weekStrip
                    todayCard
                    goalCard
                    let entries = muscleEntries
                    targetMusclesCard(entries)
                    if !entries.isEmpty {
                        recoveryCard(entries)
                    }
                }
                .padding(.horizontal, DS.screenPadding)
                .padding(.bottom, 80)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { workoutInProgress }
            .dsStatusBarCover()
            .dsScreen()
            .navigationDestination(for: Destination.self) { destination in
                switch destination {
                case .preview(let routine):
                    WorkoutPreviewView(workoutRoutine: routine) {
                        routine.createWorkout(context: managedObjectContext).startUnlessInProgress()
                    }
                }
            }
        }
        .sheet(item: $sheet) { sheet in
            Group {
                switch sheet {
                case .history: HistoryView()
                case .exercises: ExerciseMuscleGroupsView()
                case .plans: StartWorkoutView()
                case .feed: FeedView()
                }
            }
            .environmentObject(settingsStore)
            .environmentObject(exerciseStore)
            .environmentObject(RestTimerStore.shared)
            .environment(\.managedObjectContext, managedObjectContext)
        }
        .onReceive(NotificationCenter.default.publisher(for: Workout.showCurrentWorkoutNotification)) { _ in
            path.removeAll()
            if sheet != nil {
                // the workout was started from one of the sheets, it has to be gone before the workout can be presented
                sheet = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { showWorkout = true }
            } else {
                showWorkout = true
            }
        }
        .fullScreenCover(isPresented: $showWorkout) {
            ActiveWorkoutCover()
                .environmentObject(settingsStore)
                .environmentObject(exerciseStore)
                .environmentObject(RestTimerStore.shared)
                .environment(\.managedObjectContext, managedObjectContext)
        }
    }
}

/// Shows the current workout and closes itself when it is finished or cancelled.
struct ActiveWorkoutCover: View {
    @Environment(\.dismiss) private var dismiss
    @FetchRequest(fetchRequest: Workout.currentWorkoutFetchRequest) var currentWorkouts
    
    var body: some View {
        Group {
            if let workout = currentWorkouts.first {
                CurrentWorkoutView(workout: workout)
            } else {
                DS.bg.ignoresSafeArea().onAppear { dismiss() }
            }
        }
        .onChange(of: currentWorkouts.isEmpty) { if currentWorkouts.isEmpty { dismiss() } }
    }
}
