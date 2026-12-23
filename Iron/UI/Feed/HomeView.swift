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

/// Which plan the home screen shows and which of its routines comes next.
enum ProgramSettings {
    static let activePlanKey = "activePlanUUID"
    static let nextRoutineKey = "nextRoutineUUID"
    static let nextRoutineDateKey = "nextRoutineDate"
}

/// The workout tab: the days of the program, the exercises of the selected day and the button that starts it.
struct HomeView: View {
    @Environment(\.managedObjectContext) var managedObjectContext
    @EnvironmentObject var exerciseStore: ExerciseStore
    @EnvironmentObject var settingsStore: SettingsStore
    
    @FetchRequest(fetchRequest: ActivityCalendarView.fetchRequest) var workoutHistory
    @FetchRequest(fetchRequest: Workout.currentWorkoutFetchRequest) var currentWorkouts
    @FetchRequest(fetchRequest: StartWorkoutView.fetchRequest) var workoutPlans
    
    @AppStorage(ProgramSettings.activePlanKey) private var activePlanUUID = ""
    @AppStorage(ProgramSettings.nextRoutineKey) private var nextRoutineUUID = ""
    @AppStorage(ProgramSettings.nextRoutineDateKey) private var nextRoutineDate = 0.0
    @AppStorage("didFinishOnboarding") private var didFinishOnboarding = false
    
    /// the screens of the original app, they bring their own navigation
    private enum SheetType: Identifiable {
        case exercises, plans, profile
        case edit(WorkoutRoutine), swap(WorkoutRoutineExercise), info(Exercise)
        
        var id: String {
            switch self {
            case .exercises: return "exercises"
            case .plans: return "plans"
            case .profile: return "profile"
            case .edit(let routine): return "edit" + routine.objectID.uriRepresentation().absoluteString
            case .swap(let routineExercise): return "swap" + routineExercise.objectID.uriRepresentation().absoluteString
            case .info(let exercise): return "info" + exercise.uuid.uuidString
            }
        }
    }
    
    @State private var sheet: SheetType?
    @State private var showWorkout = false
    @State private var showNewProgramConfirmation = false
    /// the day that is shown, the day of today when nil
    @State private var selection: Int?
    
    /// the routines of the active plan are the days of the program
    private var routines: [WorkoutRoutine] {
        let plan = workoutPlans.first { $0.uuid?.uuidString == activePlanUUID } ?? workoutPlans.first { ($0.workoutRoutines?.count ?? 0) > 0 }
        return plan?.workoutRoutines?.array as? [WorkoutRoutine] ?? []
    }
    
    /// the day that was set as the workout of today, until a workout is finished
    private var chosenRoutine: WorkoutRoutine? {
        guard !nextRoutineUUID.isEmpty, let routine = routines.first(where: { $0.uuid?.uuidString == nextRoutineUUID }) else { return nil }
        let finishedSince = workoutHistory.contains { $0.safeStart.timeIntervalSince1970 > nextRoutineDate }
        return finishedSince ? nil : routine
    }
    
    private var todayIndex: Int {
        let routines = self.routines
        if let chosen = chosenRoutine, let index = routines.firstIndex(of: chosen) { return index }
        let didWorkoutToday = workoutHistory.first.map { Calendar.current.isDateInToday($0.safeStart) } ?? false
        if !didWorkoutToday, let index = routines.firstIndex(where: { $0.isPlanned(on: Date()) }) { return index }
        if let last = workoutHistory.first(where: { $0.workoutRoutine.map { routines.contains($0) } ?? false })?.workoutRoutine, let index = routines.firstIndex(of: last) {
            return (index + 1) % routines.count
        }
        return 0
    }
    
    private var selectedIndex: Int {
        min(selection ?? todayIndex, max(routines.count - 1, 0))
    }
    
    private func dayTitle(_ index: Int) -> String {
        String(format: "Day %lld".localized, index + 1)
    }
    
    // MARK: Header
    
    private func dayLabel(_ index: Int?) -> some View {
        ZStack { // keeps its place when there is no such day
            Color.clear.frame(width: 0, height: 0)
            if let index = index, routines.indices.contains(index) {
                Button { withAnimation { selection = index } } label: {
                    Text(dayTitle(index))
                        .font(.title2.weight(.semibold))
                        .foregroundColor(index == selectedIndex ? DS.ink : DS.faint)
                        .lineLimit(1)
                        .fixedSize()
                }
                .buttonStyle(.plain)
            }
        }
    }
    
    private var header: some View {
        ZStack(alignment: .bottom) {
            HStack(alignment: .bottom, spacing: 26) {
                dayLabel(selectedIndex - 1).frame(maxWidth: .infinity, alignment: .trailing)
                VStack(spacing: 0) {
                    Text("Today")
                        .font(.subheadline)
                        .foregroundColor(DS.sub)
                        .opacity(selectedIndex == todayIndex ? 1 : 0)
                    dayLabel(selectedIndex)
                }
                dayLabel(selectedIndex + 1).frame(maxWidth: .infinity, alignment: .leading)
            }
            .clipped()
            HStack {
                Menu {
                    if routines.indices.contains(selectedIndex) {
                        Button("Edit Workout", systemImage: "pencil") { sheet = .edit(routines[selectedIndex]) }
                    }
                    Button("Exercises", systemImage: "tray.full") { sheet = .exercises }
                    Button("Workout Plans", systemImage: "list.bullet.rectangle") { sheet = .plans }
                    Divider()
                    Button("Empty Workout", systemImage: "plus") { Workout.create(context: managedObjectContext).startUnlessInProgress() }
                } label: {
                    DSCircleLabel(systemImage: "ellipsis")
                }
                .accessibilityLabel(Text("More"))
                Spacer()
                DSCircleButton(systemImage: "person.fill") { sheet = .profile }
                    .accessibilityLabel(Text("Profile"))
            }
        }
        .padding(.horizontal, DS.screenPadding)
        .frame(height: 48)
    }
    
    private func pill(_ text: String) -> some View {
        let parts = text.split(separator: " ", maxSplits: 1).map(String.init)
        return (Text(parts.first ?? "").foregroundColor(DS.ink).fontWeight(.medium) + Text(parts.count > 1 ? " " + parts[1] : "").foregroundColor(DS.sub))
            .font(.subheadline)
            .padding(.horizontal, 12)
            .frame(height: 31)
            .overlay(Capsule().stroke(DS.line))
    }
    
    // MARK: Day
    
    private func subtitle(_ routineExercise: WorkoutRoutineExercise) -> String {
        let sets = routineExercise.workoutRoutineSets?.array as? [WorkoutRoutineSet] ?? []
        guard let first = sets.first, let reps = WorkoutRoutineSetCell.repetitionIntervalString(minRepetitions: first.minRepetitions?.intValue, maxRepetitions: first.maxRepetitions?.intValue) else { return Plural.sets(sets.count) }
        let isTimeBased = routineExercise.exercise(in: exerciseStore.exercises)?.isTimeBased ?? false
        return String(format: (isTimeBased ? "%@ of %@ sec" : "%@ of %@ reps").localized, Plural.sets(sets.count), reps)
    }
    
    private func exerciseRow(_ routineExercise: WorkoutRoutineExercise, in routine: WorkoutRoutine) -> some View {
        let exercise = routineExercise.exercise(in: exerciseStore.exercises)
        return Button {
            if let exercise = exercise { sheet = .info(exercise) }
        } label: {
            HStack(spacing: 14) {
                ExerciseThumbnail(exercise: exercise, size: 56)
                VStack(alignment: .leading, spacing: 2) {
                    Text(exercise?.title ?? "Unknown Exercise".localized).font(.headline).foregroundColor(DS.ink).lineLimit(1)
                    Text(subtitle(routineExercise)).font(.subheadline).foregroundColor(DS.sub).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Swap Exercise", systemImage: "arrow.triangle.2.circlepath") { sheet = .swap(routineExercise) }
            Button("Edit Workout", systemImage: "pencil") { sheet = .edit(routine) }
            Divider()
            if let exercise = exercise {
                Button("View Exercise", systemImage: "figure.strengthtraining.traditional") { sheet = .info(exercise) }
            }
        }
    }
    
    private func day(_ index: Int) -> some View {
        let routine = routines[index]
        return ScrollView {
            VStack(spacing: 26) {
                VStack(spacing: 0) {
                    ForEach(Array(routine.routineExercises.enumerated()), id: \.element.objectID) { offset, routineExercise in
                        if offset > 0 { DSDivider() }
                        exerciseRow(routineExercise, in: routine)
                    }
                    if routine.routineExercises.isEmpty {
                        Button { sheet = .edit(routine) } label: {
                            Text("Add an Exercise").font(.subheadline).foregroundColor(DS.ink).frame(maxWidth: .infinity).padding(.vertical, 20)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .background(DS.card, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                
                if currentWorkouts.first != nil {
                    Text("A workout is in progress").font(.subheadline).foregroundColor(DS.faint)
                } else if index == todayIndex {
                    Text("The weights are filled in from your last workouts — get lifting!")
                        .font(.subheadline).foregroundColor(DS.faint).multilineTextAlignment(.center).padding(.horizontal, 40)
                } else {
                    Button { showNewProgramConfirmation = true } label: {
                        HStack(spacing: 6) {
                            Text("Don't like this program?").font(.subheadline)
                            Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                        }
                        .foregroundColor(DS.faint)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 8)
            .padding(.top, 20)
            .padding(.bottom, 24)
        }
        .scrollBounceBehavior(.basedOnSize)
    }
    
    // MARK: Button
    
    private func bigButton(_ title: String, systemImage: String? = nil, prominent: Bool = true, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let systemImage = systemImage { Image(systemName: systemImage).font(.system(size: 17, weight: .semibold)) }
                Text(title.localized).font(.system(size: 17, weight: .medium))
            }
            .foregroundColor(prominent ? DS.onAccent : DS.sub)
            .frame(maxWidth: .infinity)
            .frame(height: 55)
            .background(prominent ? DS.accent : DS.card, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, DS.screenPadding)
        .padding(.bottom, 10)
    }
    
    @ViewBuilder
    private var bottomButton: some View {
        if let workout = currentWorkouts.first {
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                bigButton(String(format: "Continue Workout · %@".localized, Self.shortDuration(workout.safeDuration)), systemImage: "play.fill") { showWorkout = true }
            }
        } else if routines.indices.contains(selectedIndex) {
            let routine = routines[selectedIndex]
            if selectedIndex == todayIndex {
                bigButton("Start Workout", systemImage: "play.fill") {
                    routine.createWorkout(context: managedObjectContext).startUnlessInProgress()
                }
            } else {
                bigButton("Set as Today's Workout", prominent: false) {
                    nextRoutineDate = Date().timeIntervalSince1970
                    nextRoutineUUID = routine.uuid?.uuidString ?? ""
                }
            }
        }
    }
    
    static func shortDuration(_ duration: TimeInterval) -> String {
        let minutes = Int(duration) / 60
        return minutes >= 60 ? String(format: "%d:%02d", minutes / 60, minutes % 60) : String(format: "%d:%02d", minutes, Int(duration) % 60)
    }
    
    private var emptyState: some View {
        VStack(spacing: 12) {
            Text("No Workout Plan Yet").font(.title3.weight(.semibold)).foregroundColor(DS.ink)
            Text("Create a plan or start an empty workout.").font(.subheadline).foregroundColor(DS.sub).multilineTextAlignment(.center)
            HStack {
                Button { didFinishOnboarding = false } label: { DSChip(text: "Create a Program".localized, font: .footnote, background: DS.accentTint) }
                Button { sheet = .plans } label: { DSChip(text: "Workout Plans".localized, font: .footnote, background: DS.accentTint) }
            }
            .buttonStyle(.plain)
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .background(DS.card, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .padding(.horizontal, 8)
        .padding(.top, 20)
        .frame(maxHeight: .infinity, alignment: .top)
    }
    
    var body: some View {
        let routines = self.routines
        VStack(spacing: 0) {
            header
            if routines.indices.contains(selectedIndex) {
                let routine = routines[selectedIndex]
                HStack(spacing: 6) {
                    pill(WorkoutEstimate.durationString(WorkoutEstimate.duration(sets: routine.numberOfSets)))
                    pill(Plural.exercises(routine.routineExercises.count))
                }
                .padding(.top, 14)
                TabView(selection: Binding(get: { selectedIndex }, set: { selection = $0 })) {
                    ForEach(routines.indices, id: \.self) { index in
                        day(index).tag(index)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
            } else {
                emptyState
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { bottomButton }
        .background(DS.bg.ignoresSafeArea())
        .onReceive(NotificationCenter.default.publisher(for: Workout.showCurrentWorkoutNotification)) { _ in
            if sheet != nil {
                // the workout was started from one of the sheets, it has to be gone before the workout can be presented
                sheet = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { showWorkout = true }
            } else {
                showWorkout = true
            }
        }
        .onChange(of: workoutHistory.count) { selection = nil } // back to the day of today after a workout
        .confirmationDialog("A new program is built from your answers. The current one stays in the workout plans.", isPresented: $showNewProgramConfirmation, titleVisibility: .visible) {
            Button("Create a New Program") { didFinishOnboarding = false }
        }
        .sheet(item: $sheet) { sheet in
            Group {
                switch sheet {
                case .exercises: ExerciseMuscleGroupsView()
                case .plans: StartWorkoutView()
                case .profile: ProfileView()
                case .edit(let routine): NavigationStack { WorkoutRoutineView(workoutRoutine: routine) }
                case .info(let exercise): NavigationStack { ExerciseDetailView(exercise: exercise) }
                case .swap(let routineExercise):
                    NavigationStack {
                        ExerciseSingleSelectionView(exerciseGroups: ExerciseStore.splitIntoMuscleGroups(exercises: exerciseStore.shownExercises)) { exercise in
                            routineExercise.exerciseUuid = exercise.uuid
                            routineExercise.workoutRoutine?.objectWillChange.send()
                            self.managedObjectContext.saveOrCrash()
                            self.sheet = nil
                        }
                        .navigationTitle("Swap Exercise")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button(role: .close) { self.sheet = nil }
                            }
                        }
                    }
                }
            }
            .environmentObject(settingsStore)
            .environmentObject(exerciseStore)
            .environmentObject(RestTimerStore.shared)
            .environment(\.managedObjectContext, managedObjectContext)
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

/// The progress tab: history and statistics, the yearly goal and what the muscles got lately.
struct ProgressTabView: View {
    @Environment(\.managedObjectContext) var managedObjectContext
    @EnvironmentObject var exerciseStore: ExerciseStore
    @EnvironmentObject var settingsStore: SettingsStore
    
    @FetchRequest(fetchRequest: ActivityCalendarView.fetchRequest) var workoutHistory
    
    @AppStorage("yearlyWorkoutGoal") private var goal = 100
    
    private enum SheetType: Identifiable {
        case history, statistics, plans, profile
        var id: Self { self }
    }
    
    @State private var sheet: SheetType?
    @State private var showGoalEditor = false
    
    private var calendar: Calendar { AppCalendar.current }
    
    private func link(_ systemImage: String, _ title: String, _ subtitle: String, _ sheet: SheetType) -> some View {
        Button { self.sheet = sheet } label: {
            HStack(spacing: 12) {
                DSDot { Image(systemName: systemImage).font(.footnote).foregroundColor(DS.ink) }
                VStack(alignment: .leading, spacing: 1) {
                    Text(title.localized).font(.callout.weight(.semibold)).foregroundColor(DS.ink)
                    Text(subtitle).font(.caption).foregroundColor(DS.sub)
                }
                Spacer(minLength: 0)
                DSChevron()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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
                Spacer()
                Button { showGoalEditor = true } label: {
                    DSChip(text: "Change".localized, font: .footnote, background: DS.accentTint)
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
    
    private func targetMusclesCard(_ entries: [MuscleEntry]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Target Muscles").font(.headline).foregroundColor(DS.ink)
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
        .dsCard()
    }
    
    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                HStack {
                    Text("Progress").font(.largeTitle.bold()).foregroundColor(DS.ink)
                    Spacer()
                    DSCircleButton(systemImage: "person.fill") { sheet = .profile }
                        .accessibilityLabel(Text("Profile"))
                }
                .padding(.top, 8)
                .padding(.bottom, 6)
                
                VStack(spacing: 0) {
                    link("clock", "Workout History", Plural.workouts(workoutHistory.count), .history)
                    DSDivider()
                    link("chart.bar", "Statistics", "Charts and records".localized, .statistics)
                }
                .background(DS.card, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                
                goalCard
                let entries = muscleEntries
                targetMusclesCard(entries)
                if !entries.isEmpty {
                    recoveryCard(entries)
                }
            }
            .padding(.horizontal, DS.screenPadding)
            .padding(.bottom, 40)
        }
        .dsStatusBarCover()
        .background(DS.bg.ignoresSafeArea())
        .sheet(item: $sheet) { sheet in
            Group {
                switch sheet {
                case .history: HistoryView()
                case .statistics: FeedView()
                case .plans: StartWorkoutView()
                case .profile: ProfileView()
                }
            }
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
