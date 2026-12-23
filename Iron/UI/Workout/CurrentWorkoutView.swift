//
//  CurrentWorkoutView.swift
//  Sunrise Fit
//
//  Created by Karim Abou Zeid on 19.07.19.
//  Copyright © 2019 Karim Abou Zeid Software. All rights reserved.
//

import SwiftUI
import StoreKit
import AVKit
import HealthKit
import WorkoutDataKit
import os.log

struct CurrentWorkoutView: View {
    @Environment(\.managedObjectContext) var managedObjectContext
    @EnvironmentObject var restTimerStore: RestTimerStore
    @EnvironmentObject var exerciseStore: ExerciseStore
    @EnvironmentObject var settingsStore: SettingsStore
    @Environment(\.requestReview) private var requestReview
    
    @ObservedObject var workout: Workout
    
    @State private var showingCancelActionSheet = false
    @State private var activeSheet: SheetType?
    
    private enum SheetType: Identifiable {
        case exerciseSelector
        case finish
        
        var id: Self { self }
    }
    
    private func sheetView(type: SheetType) -> AnyView {
        switch type {
        case .exerciseSelector:
            return AddExercisesSheet(
                exercises: exerciseStore.shownExercises,
                recentExercises: AddExercisesSheet.loadRecentExercises(context: managedObjectContext, exercises: exerciseStore.shownExercises),
                onAdd: { selection in
                    for exercise in selection {
                        let workoutExercise = WorkoutExercise.create(context: self.managedObjectContext)
                        self.workout.addToWorkoutExercises(workoutExercise)
                        workoutExercise.exerciseUuid = exercise.uuid
                        precondition(self.workout.isCurrentWorkout == true)
                        workoutExercise.addToWorkoutSets(self.createDefaultWorkoutSets(workoutExercise: workoutExercise))
                    }
                    self.managedObjectContext.saveOrCrash()
                }
            ).typeErased
        case .finish:
            return self.finishWorkoutSheet.typeErased
        }
    }
    
    private func createDefaultWorkoutSets(workoutExercise: WorkoutExercise) -> NSOrderedSet {
        var numberOfSets = 3
        // try to guess the number of sets
        if let history = try? managedObjectContext.fetch(workoutExercise.historyFetchRequest), history.count >= 3 {
            // one month since last workout and at least three workouts
            if let firstHistoryStart = history[0].workout?.start, let thirdHistoryStart = history[2].workout?.start {
                let cutoff = min(thirdHistoryStart, Calendar.current.date(byAdding: .month, value: -1, to: firstHistoryStart)!)
                let filteredAndSortedHistory = history
                    .filter {
                        guard let start = $0.workout?.start else { return false }
                        return start >= cutoff
                }
                .sorted {
                    ($0.workoutSets?.count ?? 0) < ($1.workoutSets?.count ?? 0)
                }
                
                assert(filteredAndSortedHistory.count >= 3)
                let median = filteredAndSortedHistory[filteredAndSortedHistory.count / 2]
                numberOfSets = median.workoutSets?.count ?? numberOfSets
            }
        }
        var workoutSets = [WorkoutSet]()
        for _ in 0..<numberOfSets {
            let workoutSet = WorkoutSet.create(context: managedObjectContext)
            workoutSets.append(workoutSet)
        }
        return NSOrderedSet(array: workoutSets)
    }

    private var workoutExercises: [WorkoutExercise] {
        workout.workoutExercises?.array as? [WorkoutExercise] ?? []
    }
    
    @State private var workoutCommentInput: String? = nil
    private var workoutComment: Binding<String> {
        Binding(
            get: {
                self.workoutCommentInput ?? self.workout.comment ?? ""
        },
            set: { newValue in
                self.workoutCommentInput = newValue
        }
        )
    }
    private func adjustAndSaveWorkoutCommentInput() {
        guard let newValue = workoutCommentInput?.trimmingCharacters(in: .whitespacesAndNewlines) else { return }
        workoutCommentInput = newValue
        workout.comment = newValue.isEmpty ? nil : newValue
        self.managedObjectContext.saveOrCrash()

    }
    
    @State private var workoutTitleInput: String? = nil
    private var workoutTitle: Binding<String> {
        Binding(
            get: {
                self.workoutTitleInput ?? self.workout.title ?? ""
            },
            set: { newValue in
                self.workoutTitleInput = newValue
            }
        )
    }
    private func adjustAndSaveWorkoutTitleInput() {
        guard let newValue = workoutTitleInput?.trimmingCharacters(in: .whitespacesAndNewlines) else { return }
        workoutTitleInput = newValue
        workout.title = newValue.isEmpty ? nil : newValue
    }
    
    private func currentWorkoutExerciseDetailView(workoutExercise: WorkoutExercise) -> some View {
        WorkoutExerciseDetailView(workoutExercise: workoutExercise)
            .environmentObject(settingsStore)
    }

    private func workoutExerciseCell(workoutExercise: WorkoutExercise) -> some View {
        let exercise = workoutExercise.exercise(in: exerciseStore.exercises)
        let totalSets = workoutExercise.workoutSets?.count ?? 0
        let completedSets = workoutExercise.numberOfCompletedSets ?? 0
        let isCompleted = workoutExercise.isCompleted ?? false
        
        return NavigationLink(destination: currentWorkoutExerciseDetailView(workoutExercise: workoutExercise)) {
            HStack(spacing: 12) {
                ExerciseThumbnail(exercise: exercise)
                
                VStack(alignment: .leading, spacing: 2) {
                    if isInSuperset(workoutExercise) {
                        Text("Superset")
                            .font(.caption2.weight(.bold))
                            .textCase(.uppercase)
                            .foregroundColor(.black)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(Color.accentColor, in: Capsule())
                    }
                    Text(exercise?.title ?? "Unknown Exercise".localized)
                        .font(.headline)
                        .foregroundColor(isCompleted ? .secondary : .primary)
                        .lineLimit(1)
                    Text(String(format: "%lld sets".localized, totalSets))
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                
                Spacer(minLength: 0)
                
                if isCompleted {
                    Image(systemName: "checkmark")
                        .font(Font.caption.weight(.bold))
                        .foregroundColor(.black)
                        .frame(width: 24, height: 24)
                        .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                } else if totalSets > 0 {
                    Text("\(completedSets * 100 / totalSets)%")
                        .font(Font.footnote.monospacedDigit())
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color(.tertiarySystemFill), in: Capsule())
                }
            }
            .padding(.vertical, 2)
        }
    }
    
    private func isInSuperset(_ workoutExercise: WorkoutExercise) -> Bool {
        let exercises = workoutExercises
        guard let index = exercises.firstIndex(of: workoutExercise) else { return false }
        return workoutExercise.supersetWithNext && index < exercises.count - 1 || index > 0 && exercises[index - 1].supersetWithNext
    }
    
    private func stat(_ title: String, _ value: String) -> some View {
        VStack(spacing: 4) {
            Text(title.localized.uppercased())
                .font(.caption)
                .foregroundColor(.secondary)
            Text(value)
                .font(Font.headline.monospacedDigit())
        }
        .frame(maxWidth: .infinity)
    }
    
    private var targetMuscles: [TargetMusclesView.Entry] {
        TargetMusclesView.entries(for: workout, exercises: exerciseStore.exercises)
    }
    
    private var stats: some View {
        HStack(spacing: 0) {
            stat("Time", Workout.durationFormatter.string(from: workout.safeDuration) ?? "")
            Divider().frame(height: 28)
            stat("Volume", WeightUnit.format(weight: workout.totalCompletedWeight ?? 0, from: .metric, to: settingsStore.weightUnit))
            Divider().frame(height: 28)
            stat("Sets", "\(workout.numberOfCompletedSets ?? 0)")
        }
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets())
    }
    
    private func finishWorkout() {
        workout.finishOrCrash()
        
        // haptic feedback
        let feedbackGenerator = UINotificationFeedbackGenerator()
        feedbackGenerator.prepare()
        feedbackGenerator.notificationOccurred(.success)
        AudioServicesPlaySystemSound(1103) // Tink sound
        
        UserDefaults.standard.finishedWorkoutsCount += 1
        if UserDefaults.standard.finishedWorkoutsCount == 6 {
            // ask for review after the user finishes his third workout
            requestReview()
        }
    }
    
    @State private var finishWorkoutSheetActivityItems: [Any]?
    private var finishWorkoutSheet: some View {
        NavigationStack {
            WorkoutLog(workout: self.workout)
                .navigationTitle("Finish Workout")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(role: .close) {
                            self.activeSheet = nil
                        }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Share", systemImage: "square.and.arrow.up") {
                            guard let logText = self.workout.logText(in: self.exerciseStore.exercises, weightUnit: self.settingsStore.weightUnit) else { return }
                            self.finishWorkoutSheetActivityItems = [logText]
                        }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Finish") {
                            self.finishWorkout()
                        }
                    }
                }
                .overlay(ActivitySheet(activityItems: $finishWorkoutSheetActivityItems))
                .environmentObject(settingsStore)
                .environmentObject(exerciseStore)
        }
    }
    
    private func cancelWorkout() {
        workout.cancelOrCrash()
        
        let feedbackGenerator = UINotificationFeedbackGenerator()
        feedbackGenerator.prepare()
        feedbackGenerator.notificationOccurred(.success)
    }
    
    private var cancelButton: some View {
        Button("Cancel") {
            if (self.workout.workoutExercises?.count ?? 0) == 0 {
                // the workout is empty, do not need confirm to cancel
                self.cancelWorkout()
            } else {
                self.showingCancelActionSheet = true
            }
        }
        .confirmationDialog("This cannot be undone.", isPresented: $showingCancelActionSheet, titleVisibility: .visible) {
            Button("Discard Workout", role: .destructive) {
                self.cancelWorkout()
            }
        }
    }
    
    @Environment(\.dismiss) private var dismiss
    @State private var showDetailsEditor = false
    
    private var currentExercise: WorkoutExercise? {
        workoutExercises.first { !($0.isCompleted ?? false) }
    }
    
    @ObservedObject private var warmUpStore = WarmUpStore.shared
    
    /// the warm-up exercises of the routine, they are ticked off before the first exercise
    private var warmUps: [WarmUp] {
        guard let routine = workout.workoutRoutine, routine.includesWarmUp else { return [] }
        return warmUpStore.warmUps(for: routine, exercises: exerciseStore.exercises)
    }
    
    private var currentWarmUp: WarmUp? {
        let done = warmUpStore.done(in: workout)
        return warmUps.first { !done.contains($0.id) }
    }
    
    private func nowTag() -> some View {
        Text("Now")
            .font(.caption2.weight(.bold))
            .textCase(.uppercase)
            .foregroundColor(DS.onAccent)
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(DS.accent, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .fixedSize()
            .rotationEffect(.degrees(-90))
            .frame(width: 18, height: 60)
    }
    
    private func warmUpCard(_ warmUp: WarmUp) -> some View {
        let isDone = warmUpStore.done(in: workout).contains(warmUp.id)
        return Button { warmUpStore.toggle(warmUp, in: workout) } label: {
            HStack(spacing: 6) {
                if warmUp == currentWarmUp { nowTag() }
                HStack(spacing: 12) {
                    WarmUpThumbnail(warmUp: warmUp, size: 48)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(warmUp.title.localized).font(.headline).foregroundColor(isDone ? DS.sub : DS.ink).lineLimit(1)
                        Text(WarmUp.caption).font(.caption).foregroundColor(DS.sub)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "checkmark")
                        .font(.caption.weight(.bold))
                        .foregroundColor(isDone ? DS.onAccent : .clear)
                        .frame(width: 22, height: 22)
                        .background(isDone ? DS.accent : DS.chip, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .padding(EdgeInsets(top: 9, leading: 10, bottom: 9, trailing: 14))
                .background(DS.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            }
        }
        .buttonStyle(.plain)
    }
    
    private func exerciseCard(_ workoutExercise: WorkoutExercise) -> some View {
        let exercise = workoutExercise.exercise(in: exerciseStore.exercises)
        let totalSets = workoutExercise.workoutSets?.count ?? 0
        let completedSets = workoutExercise.numberOfCompletedSets ?? 0
        let isCompleted = workoutExercise.isCompleted ?? false
        var subtitle = Plural.setsShort(totalSets)
        // the warm-up set has no target repetitions
        if let first = (workoutExercise.workoutSets?.array as? [WorkoutSet])?.first(where: { $0.minTargetRepetitions != nil || $0.maxTargetRepetitions != nil }), let reps = WorkoutRoutineSetCell.repetitionIntervalString(minRepetitions: first.minTargetRepetitions?.intValue, maxRepetitions: first.maxTargetRepetitions?.intValue) {
            subtitle += "  •  " + reps + " " + ((exercise?.isTimeBased ?? false) ? "sec" : "reps").localized
        }
        if isInSuperset(workoutExercise) { subtitle = "Superset".localized + "  •  " + subtitle }
        
        return HStack(spacing: 6) {
            if workoutExercise == currentExercise, currentWarmUp == nil {
                nowTag()
            }
            DSExerciseRow(exercise: exercise, subtitle: subtitle) {
                if isCompleted {
                    Image(systemName: "checkmark")
                        .font(.caption.weight(.bold))
                        .foregroundColor(DS.onAccent)
                        .frame(width: 22, height: 22)
                        .background(DS.accent, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                } else {
                    DSChip(text: "\(totalSets > 0 ? completedSets * 100 / totalSets : 0)%", font: .footnote, foreground: DS.sub)
                }
            }
            .padding(EdgeInsets(top: 9, leading: 10, bottom: 9, trailing: 14))
            .background(DS.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .background(
            NavigationLink("", destination: currentWorkoutExerciseDetailView(workoutExercise: workoutExercise)).opacity(0)
        )
    }
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                DSNavBar(title: workout.displayTitle(in: exerciseStore.exercises)) {
                    DSCircleButton(systemImage: "xmark") { self.dismiss() }
                } trailing: {
                    Menu {
                        Button("Review & Finish", systemImage: "checkmark") { self.activeSheet = .finish }
                        Button("Add Exercises", systemImage: "plus") { self.activeSheet = .exerciseSelector }
                        Button("Edit Workout", systemImage: "pencil") { self.showDetailsEditor = true }
                        Button("Discard Workout", systemImage: "trash", role: .destructive) {
                            if (self.workout.workoutExercises?.count ?? 0) == 0 { self.cancelWorkout() } else { self.showingCancelActionSheet = true }
                        }
                    } label: {
                        DSCircleLabel(systemImage: "ellipsis")
                    }
                }
                
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    DSStats(items: [
                        ("Calories", "\(WorkoutEstimate.kcal(duration: workout.safeDuration))"),
                        ("Time", WorkoutEstimate.durationString(workout.safeDuration)),
                        ("Volume", WeightUnit.format(weight: workout.totalCompletedWeight ?? 0, from: .metric, to: settingsStore.weightUnit)),
                    ])
                }
                .padding(.horizontal, 8)
                
                List {
                    ForEach(warmUps) { warmUp in
                        warmUpCard(warmUp)
                            .dsListRow(bottom: 12)
                    }
                    ForEach(workoutExercises) { workoutExercise in
                        exerciseCard(workoutExercise)
                            .dsListRow(bottom: 12)
                    }
                    .onDelete { offsets in
                        let workoutExercises = self.workoutExercises
                        for i in offsets {
                            let workoutExercise = workoutExercises[i]
                            self.managedObjectContext.delete(workoutExercise)
                            workoutExercise.workout?.removeFromWorkoutExercises(workoutExercise)
                        }
                    }
                    .onMove { source, destination in
                        var workoutExercises = self.workoutExercises
                        workoutExercises.move(fromOffsets: source, toOffset: destination)
                        self.workout.workoutExercises = NSOrderedSet(array: workoutExercises)
                    }
                    
                    Button {
                        self.activeSheet = .exerciseSelector
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "plus").font(.footnote.weight(.semibold))
                            Text("Add Exercises").font(.subheadline)
                        }
                        .foregroundColor(DS.ink)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                    }
                    .buttonStyle(.plain)
                    .dsListRow(bottom: 90)
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .environment(\.defaultMinListRowHeight, 0)
                .padding(.top, 4)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                Button {
                    self.activeSheet = .finish
                } label: {
                    TimelineView(.periodic(from: .now, by: 1)) { _ in
                        HStack(spacing: 10) {
                            Image(systemName: "pause.fill").font(.system(size: 15))
                            Text(String(format: "%d:%02d:%02d", Int(workout.safeDuration) / 3600, Int(workout.safeDuration) / 60 % 60, Int(workout.safeDuration) % 60))
                                .font(.title3.weight(.semibold).monospacedDigit())
                        }
                        .foregroundColor(DS.ink)
                        .frame(maxWidth: .infinity)
                        .frame(height: 52)
                        .background(DS.accentTint, in: Capsule())
                        .overlay(Capsule().stroke(DS.accent, lineWidth: 1))
                    }
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 24)
                .padding(.bottom, 8)
            }
            .background(alignment: .top) {
                LinearGradient(colors: [Color(white: 0.5).opacity(0.33), .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: 440)
                    .ignoresSafeArea()
            }
            .dsAttribution()
            .dsScreen()
            .confirmationDialog("This cannot be undone.", isPresented: $showingCancelActionSheet, titleVisibility: .visible) {
                Button("Discard Workout", role: .destructive) {
                    self.cancelWorkout()
                }
            }
            .alert("Edit Workout", isPresented: $showDetailsEditor) {
                TextField("Title", text: workoutTitle)
                TextField("Comment", text: workoutComment)
                Button("Done") {
                    self.adjustAndSaveWorkoutTitleInput()
                    self.adjustAndSaveWorkoutCommentInput()
                }
            }
        }
        .sheet(item: $activeSheet) { type in
            self.sheetView(type: type)
        }
    }
}

/// The still image of the exercise animation, or a placeholder for exercises without one.
struct ExerciseThumbnail: View {
    let exercise: Exercise?
    var size: CGFloat = 48
    
    var body: some View {
        ZStack {
            Color(.tertiarySystemFill)
            if let url = exercise.flatMap({ ExerciseMedia.thumbnailURL(for: $0) }) {
                AsyncImage(url: url) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    Color.white
                }
            } else {
                Image(systemName: "dumbbell.fill")
                    .foregroundColor(.secondary)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size / 4, style: .continuous))
    }
}

#if DEBUG
struct WorkoutView_Previews: PreviewProvider {
    static var previews: some View {
        if RestTimerStore.shared.restTimerRemainingTime == nil {
            RestTimerStore.shared.restTimerStart = Date()
            RestTimerStore.shared.restTimerDuration = 10
        }
        return CurrentWorkoutView(workout: MockWorkoutData.metricRandom.currentWorkout)
            .mockEnvironment(weightUnit: .metric)
    }
}
#endif
