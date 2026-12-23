//
//  WorkoutExerciseDetailView.swift
//  Sunrise Fit
//
//  Created by Karim Abou Zeid on 23.06.19.
//  Copyright © 2019 Karim Abou Zeid Software. All rights reserved.
//

import SwiftUI
import CoreData
import AVKit
import WorkoutDataKit

struct WorkoutExerciseDetailView : View {
    @Environment(\.managedObjectContext) var managedObjectContext
    @Environment(\.editMode) var editMode
    @EnvironmentObject var settingsStore: SettingsStore
    @EnvironmentObject var restTimerStore: RestTimerStore
    @EnvironmentObject var exerciseStore: ExerciseStore
    
    @FetchRequest(fetchRequest: WorkoutExercise.fetchRequest()) var workoutExerciseHistory // will be overwritten in init()
    @ObservedObject var workoutExercise: WorkoutExercise

    @State private var selectedWorkoutSet: WorkoutSet? = nil
    
    @State private var showExerciseInfo = false
    
    @State private var workoutExerciseCommentInput: String? = nil
    private var workoutExerciseComment: Binding<String> {
        Binding(
            get: {
                return self.workoutExerciseCommentInput ?? self.workoutExercise.comment ?? ""
            },
            set: { newValue in
                self.workoutExerciseCommentInput = newValue
            }
        )
    }
    private func adjustAndSaveWorkoutExerciseCommentInput() {
        guard let newValue = workoutExerciseCommentInput?.trimmingCharacters(in: .whitespacesAndNewlines) else { return }
        workoutExerciseCommentInput = newValue
        workoutExercise.comment = newValue.isEmpty ? nil : newValue
        self.managedObjectContext.saveOrCrash()
    }
    
    init(workoutExercise: WorkoutExercise) {
        self.workoutExercise = workoutExercise
        _workoutExerciseHistory = FetchRequest(fetchRequest: workoutExercise.historyFetchRequest)
    }

    private func workoutSets(for workoutExercise: WorkoutExercise) -> [WorkoutSet] {
        workoutExercise.workoutSets?.array as? [WorkoutSet] ?? []
    }
    
    private func indexedWorkoutSets(for workoutExercise: WorkoutExercise) -> [(Int, WorkoutSet)] {
        workoutSets(for: workoutExercise).enumerated().map { ($0 + 1, $1) }
    }
    
    private var isCurrentWorkout: Bool {
        workoutExercise.workout?.isCurrentWorkout ?? false
    }

    private var firstUncompletedSet: WorkoutSet? {
        workoutExercise.workoutSets?.first(where: { !($0 as! WorkoutSet).isCompleted }) as? WorkoutSet
    }
    
    private func select(set: WorkoutSet?, forceNoAnimation: Bool = false) {
        if let set = set, !set.isCompleted, set.repetitions == nil || set.weight == nil { // treat as uninitialized
            initRepsAndWeight(for: set)
        }
        
        // only animate if we would show/hide the editor
        if !forceNoAnimation, set == nil && selectedWorkoutSet != nil || set != nil && selectedWorkoutSet == nil {
            withAnimation {
                selectedWorkoutSet = set
            }
        } else {
            selectedWorkoutSet = set
        }
        
        if isCurrentWorkout, let uuid = set?.workoutExercise?.workout?.uuid {
            WatchConnectionManager.shared.updateAndObserveWatchWorkoutSelectedSet(workoutSet: set, uuid: uuid)
        }
    }
    
    private func initRepsAndWeight(for set: WorkoutSet) {
        let programmedWeight = set.weight // set by the routine
        defer {
            if let programmedWeight = programmedWeight {
                set.weight = programmedWeight
            }
        }
        let index = workoutExercise.workoutSets!.index(of: set)
        let previousSet: WorkoutSet?
        if index > 0 { // not the first set
            if let set = previousSetFromEqualExercise(for: set, at: index) {
                previousSet = set
            } else {
                previousSet = workoutExercise.workoutSets![index - 1] as? WorkoutSet
            }
        } else { // first set
            previousSet = workoutExerciseHistory.first?.workoutSets?.firstObject as? WorkoutSet
        }
        if let previousSet = previousSet {
            set.repetitionsValue = previousSet.repetitionsValue
            set.weightValue = previousSet.weightValue
            set.durationValue = previousSet.durationValue
        } else {
            // TODO: let the user configure default repetitions and weight
            set.repetitionsValue = 5
            if workoutExercise.exercise(in: exerciseStore.exercises)?.type == .barbell {
                let weightUnit = self.settingsStore.weightUnit
                set.weightValue = WeightUnit.convert(weight: weightUnit.barbellWeight, from: weightUnit, to: .metric)
            }
        }
        if workoutExercise.exercise(in: exerciseStore.exercises)?.isTimeBased ?? false {
            // time based sets have a duration and no repetitions
            set.repetitionsValue = 0
            set.weightValue = previousSet?.weightValue ?? 0
            set.durationValue = set.durationValue ?? set.minTargetRepetitionsValue.map { Double($0) } ?? 30
        } else {
            set.durationValue = nil
        }
    }
    
    // looks for a previous exercise where the same sequence of sets was performed
    private func previousSetFromEqualExercise(for set: WorkoutSet, at index: Int) -> WorkoutSet? {
        let exercise = workoutExerciseHistory.first {
            guard let count = $0.workoutSets?.count, index < count  else { return false }
            for i in 0..<index {
                guard let workoutSet1 = workoutExercise.workoutSets?[i] as? WorkoutSet else { return false }
                guard let workoutSet2 = $0.workoutSets?[i] as? WorkoutSet else { return false }
                if workoutSet1.weightValue != workoutSet2.weightValue || workoutSet1.repetitionsValue != workoutSet2.repetitionsValue || workoutSet1.durationValue != workoutSet2.durationValue {
                    return false
                }
            }
            return true
        }
        return exercise?.workoutSets?[index] as? WorkoutSet
    }
    
    private func moveWorkoutExerciseBehindLastBegun() {
        assert(isCurrentWorkout)
        guard let workout = workoutExercise.workout else { return }
        
        workout.removeFromWorkoutExercises(workoutExercise) // remove before doing the other stuff!
        
        let lastBegun = workout.workoutExercises?
            .compactMap { $0 as? WorkoutExercise }
            .last { $0.numberOfCompletedSets ?? 0 > 0 }
        
        if let lastBegun = lastBegun, let index = workout.workoutExercises?.index(of: lastBegun), index != NSNotFound {
            workout.insertIntoWorkoutExercises(workoutExercise, at: index + 1) // insert after last begun exercise
        } else {
            workout.insertIntoWorkoutExercises(workoutExercise, at: 0) // no workout exercise begun
        }
    }
    
    private func shouldHighlightRow(for set: WorkoutSet) -> Bool {
        !self.isCurrentWorkout || set == self.firstUncompletedSet
    }
    
    private func rpe(rpe: Double) -> some View {
        VStack {
            Group {
                Text(String(format: "%.1f", rpe))
                Text("RPE")
            }
            .font(.caption)
            .foregroundColor(.secondary)
        }
    }
    
    private var currentWorkoutSets: some View {
        ForEach(indexedWorkoutSets(for: workoutExercise), id: \.1.id) { (index, workoutSet) in
            WorkoutSetCell(workoutSet: workoutSet, index: index, colorMode: self.selectedWorkoutSet == workoutSet ? .selected : self.shouldHighlightRow(for: workoutSet) ? .activated : .deactivated, isPlaceholder: !workoutSet.isCompleted && workoutSet != self.firstUncompletedSet, showCompleted: self.isCurrentWorkout, showUpNextIndicator: self.isCurrentWorkout && self.firstUncompletedSet == workoutSet, embedded: true)
                .cardRow()
//                .listRowBackground(self.selectedWorkoutSet == workoutSet && self.editMode?.wrappedValue != .active ? Color(UIColor.systemGray4) : nil)
                .contentShape(Rectangle())
                .onTapGesture {
                    guard self.editMode?.wrappedValue != .active else { return }
                    if self.selectedWorkoutSet?.hasChanges ?? false {
                        self.managedObjectContext.saveOrCrash()
                    }
                    if self.selectedWorkoutSet == workoutSet {
                        self.select(set: nil)
                    } else if workoutSet.isCompleted || workoutSet == self.firstUncompletedSet {
                        self.select(set: workoutSet)
                    }
                }
        }
        .onDelete { offsets in
            var deletedSelectedSet = false
            let workoutSets = self.workoutSets(for: self.workoutExercise)
            for i in offsets {
                let workoutSet = workoutSets[i]
                self.managedObjectContext.delete(workoutSet)
                workoutSet.workoutExercise?.removeFromWorkoutSets(workoutSet)
                
                if workoutSet == self.selectedWorkoutSet {
                    deletedSelectedSet = true
                }
            }
            if deletedSelectedSet {
                self.select(set: self.firstUncompletedSet)
            }
            DispatchQueue.main.async { // iOS 14 beta crashes if this is not async
                self.managedObjectContext.saveOrCrash()
            }
        }
        // TODO: move is yet too buggy
        //                        .onMove { source, destination in
        //                            guard source.first != destination || source.count > 1 else { return }
        //                            // make sure the destination is completed
        //                            guard (self.workoutExercise.workoutSets![destination] as! WorkoutSet).isCompleted else { return }
        //                            // make sure all sources are completed
        //                            guard source.reduce(true, { (allCompleted, index) in
        //                                allCompleted && (self.workoutExercise.workoutSets![index] as! WorkoutSet).isCompleted
        //                            }) else { return }
        //
        //                            // TODO: replace with swift 5.1 move() function when available
        //                            guard let index = source.first else { return }
        //                            guard let workoutSet = self.workoutExercise.workoutSets?[index] as? WorkoutSet else { return }
        //                            self.workoutExercise.removeFromWorkoutSets(at: index)
        //                            self.workoutExercise.insertIntoWorkoutSets(workoutSet, at: destination)
        //                        }
    }
    
    private var addSetButton: some View {
        Button(action: {
            let workoutSet = WorkoutSet.create(context: self.workoutExercise.managedObjectContext!)
            workoutSet.workoutExercise = self.workoutExercise
            self.select(set: self.firstUncompletedSet)
            if !self.isCurrentWorkout {
                // don't allow uncompleted sets if not in current workout
                workoutSet.isCompleted = true
            }
            self.managedObjectContext.saveOrCrash()
        }) {
            HStack {
                Image(systemName: "plus")
                Text("Add Set")
            }
        }
    }
    
    private var historyWorkoutSets: some View {
        ForEach(workoutExerciseHistory) { workoutExercise in
            Group {
                WorkoutExerciseSectionHeader(workoutExercise: workoutExercise)
                    .font(.subheadline)
                    .foregroundColor(DS.sub)
                    .dsListRow(top: 16, bottom: 8)
                DSCardCap(top: true)
                workoutExercise.comment.map {
                    Text($0.enquoted)
                        .lineLimit(1)
                        .font(Font.subheadline.italic())
                        .foregroundColor(DS.sub)
                        .padding(.horizontal, 16)
                        .cardRow()
                }
                ForEach(self.indexedWorkoutSets(for: workoutExercise), id: \.1.id) { (index, workoutSet) in
                    WorkoutSetCell(workoutSet: workoutSet, index: index, colorMode: .disabled, embedded: true)
                        .cardRow()
                }
                DSCardCap(top: false)
            }
        }
    }
    
    private var restTimerDuration: TimeInterval {
        // TODO: allow customizable default rest timer for each exercise
        switch workoutExercise.exercise(in: exerciseStore.exercises)?.type {
        case .barbell:
            return settingsStore.defaultRestTimeBarbellBased
        case .dumbbell:
            return settingsStore.defaultRestTimeDumbbellBased
        default:
            return settingsStore.defaultRestTime
        }
    }
    
    private var workoutSetEditor: some View {
        WorkoutSetEditor(workoutSet: self.selectedWorkoutSet!, onDone: {
            guard let set = self.selectedWorkoutSet else { return }
            
            if !set.isCompleted {
                 assert(self.isCurrentWorkout)
                // these preconditions should never ever happen, but just to be sure
                precondition(set.weightValue >= 0)
                precondition(set.repetitionsValue >= 0)
                set.isCompleted = true
                let workout = set.workoutExercise?.workout
                workout?.start = workout?.start ?? Date()
                
                if !self.workoutExercise.supersetWithNext { // keep the exercises of a superset together
                    self.moveWorkoutExerciseBehindLastBegun()
                }
                
                let feedbackGenerator = UINotificationFeedbackGenerator()
                feedbackGenerator.prepare()
                feedbackGenerator.notificationOccurred(.success)
                AudioServicesPlaySystemSound(1103) // Tink sound
                
                if !self.workoutExercise.supersetWithNext, RestSettings.autoStart { // in a superset the rest comes after the last exercise
                    // after the last set the longer rest before the next exercise begins
                    self.restTimerStore.restTimerDuration = self.firstUncompletedSet == nil ? RestSettings.betweenExercises : self.restTimerDuration
                    self.restTimerStore.restTimerStart = Date() // start the rest timer
                }
            }
            self.select(set: self.firstUncompletedSet)
            
            self.managedObjectContext.saveOrCrash()
        })
        .glassEffect(.regular, in: .rect(cornerRadius: 28))
        .padding(.horizontal, 8)
        .padding(.bottom, 8)
        .transition(AnyTransition.move(edge: .bottom).combined(with: .opacity))
    }

    private var exercise: Exercise? {
        workoutExercise.exercise(in: exerciseStore.exercises)
    }
    
    private func action(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: systemImage).font(.system(size: 17, weight: .medium))
                Text(title.localized).font(.subheadline).lineLimit(1)
            }
            .foregroundColor(DS.ink)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }
    
    private var exerciseIndexTitle: String {
        guard isCurrentWorkout, let exercises = workoutExercise.workout?.workoutExercises, exercises.index(of: workoutExercise) != NSNotFound else { return exercise?.title ?? "" }
        return String(format: "Exercise %lld / %lld".localized, exercises.index(of: workoutExercise) + 1, exercises.count)
    }
    
    /// the animation of the exercise and the quick actions
    @ViewBuilder
    private var header: some View {
        if let exercise = exercise {
            if isCurrentWorkout, let url = ExerciseMedia.animationURL(for: exercise) {
                ExerciseAnimationView(url: url) { Color.white }
                    .frame(width: 160, height: 160)
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .frame(maxWidth: .infinity)
                    .dsListRow(top: 4, bottom: 10)
            }
            VStack(spacing: 12) {
                HStack {
                    Text(exercise.title).font(.title3.weight(.semibold)).foregroundColor(DS.ink).lineLimit(1)
                    Spacer()
                    Button { self.showExerciseInfo = true } label: {
                        DSChip(text: "Details".localized, font: .footnote, background: DS.accentTint)
                    }
                    .buttonStyle(.plain)
                }
                if isCurrentWorkout {
                    HStack(spacing: 0) {
                        action("Timer", systemImage: "timer") {
                            self.restTimerStore.restTimerDuration = self.restTimerDuration
                            self.restTimerStore.restTimerStart = Date()
                        }
                        DS.line.frame(width: 0.5, height: 32)
                        if exercise.type == .barbell {
                            action("Plates", systemImage: "scalemass") { self.showPlateCalculator = true }
                            DS.line.frame(width: 0.5, height: 32)
                        }
                        action("Replace", systemImage: "arrow.triangle.2.circlepath") { self.showReplaceSheet = true }
                    }
                }
            }
            .dsCard(padding: EdgeInsets(top: 14, leading: 16, bottom: 12, trailing: 16))
            .dsListRow()
            
            if isCurrentWorkout {
                Button { self.showWorkingWeight = true } label: {
                    HStack(spacing: 12) {
                        Text("±").font(.system(size: 18, weight: .medium))
                        Text("How to calculate working weight?").font(.subheadline.weight(.semibold)).lineLimit(1)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundColor(DS.sub)
                    }
                    .foregroundColor(DS.ink)
                    .dsCard(padding: EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16), radius: 22)
                }
                .buttonStyle(.plain)
                .dsListRow()
            }
        }
    }
    
    @State private var showReplaceSheet = false
    @State private var showWorkingWeight = false
    
    @State private var showPlateCalculator = false
    
    private var restTimerBar: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            if let remaining = restTimerStore.restTimerRemainingTime {
                HStack {
                    Text("Rest")
                        .font(.headline)
                    Spacer()
                    Button("-15s") {
                        self.restTimerStore.restTimerDuration = max((self.restTimerStore.restTimerDuration ?? 0) - 15, 0)
                    }
                    Spacer()
                    Text(restTimerDurationFormatter.string(from: abs(remaining.rounded(.up))) ?? "")
                        .font(Font.title3.weight(.semibold).monospacedDigit())
                        .foregroundColor(remaining < 0 ? .red : .primary)
                    Spacer()
                    Button("+15s") {
                        self.restTimerStore.restTimerDuration = (self.restTimerStore.restTimerDuration ?? 0) + 15
                    }
                    Spacer()
                    Button {
                        self.restTimerStore.restTimerStart = nil
                        self.restTimerStore.restTimerDuration = nil
                    } label: {
                        Image(systemName: "pause.fill")
                            .font(.footnote)
                            .foregroundColor(DS.onAccent)
                            .frame(width: 36, height: 36)
                            .background(DS.accent, in: Circle())
                    }
                    .accessibilityLabel(Text("Stop"))
                }
                .font(.subheadline)
                .buttonStyle(.plain)
                .padding(.leading, 20)
                .padding(.trailing, 8)
                .padding(.vertical, 8)
                .background(DS.chip, in: Capsule())
                .overlay(Capsule().stroke(DS.line))
                .padding(.horizontal, 24)
                .padding(.bottom, 8)
            }
        }
    }
    
    @Environment(\.dismiss) private var dismiss
    
    /// the best estimated one rep max of the last workouts, in kg
    @State private var useWholeHistory = false
    
    private var estimatedOneRepMax: Double? {
        workoutExerciseHistory.prefix(useWholeHistory ? Int.max : 5)
            .flatMap { $0.workoutSets?.array as? [WorkoutSet] ?? [] }
            .compactMap { $0.estimatedOneRepMax(maxReps: 12) }
            .max()
    }
    
    var body: some View {
        VStack(spacing: 0) {
            DSNavBar(title: exerciseIndexTitle) {
                DSCircleButton(systemImage: "chevron.left") { self.dismiss() }
            } trailing: {
                Menu {
                    Button("Exercise Info", systemImage: "info.circle") { self.showExerciseInfo = true }
                    Button("Add Set", systemImage: "plus") { self.addSet() }
                } label: {
                    DSCircleLabel(systemImage: "ellipsis")
                }
            }
            
            List {
                header
                
                DSCardCap(top: true)
                currentWorkoutSets
                HStack {
                    TextField("Comment", text: workoutExerciseComment, onEditingChanged: { isEditingTextField in
                        if !isEditingTextField {
                            self.adjustAndSaveWorkoutExerciseCommentInput()
                        }
                    })
                    .font(.subheadline)
                    Button { self.addSet() } label: {
                        DSDot { Image(systemName: "plus").font(.footnote.weight(.semibold)).foregroundColor(DS.ink) }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Add Set"))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
                .cardRow()
                DSCardCap(top: false)
                
                historyWorkoutSets
                
                Color.clear.frame(height: 12).dsListRow()
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .scrollDismissesKeyboard(.immediately)
            .environment(\.defaultMinListRowHeight, 0)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                if isCurrentWorkout {
                    restTimerBar
                }
                if selectedWorkoutSet != nil &&
                    (self.workoutExercise.workoutSets?.contains(self.selectedWorkoutSet!) ?? false) {
                    workoutSetEditor
                }
            }
        }
        .dsAttribution()
        .dsScreen()
        .navigationDestination(isPresented: $showExerciseInfo) {
            if let exercise = workoutExercise.exercise(in: exerciseStore.exercises) {
                ExerciseDetailView(exercise: exercise).environmentObject(self.settingsStore)
            }
        }
        .sheet(isPresented: $showPlateCalculator) {
            NavigationStack {
                PlateCalculatorView(totalWeight: WeightUnit.convert(weight: (selectedWorkoutSet ?? firstUncompletedSet)?.weightValue ?? 0, from: .metric, to: settingsStore.weightUnit))
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(role: .close) { self.showPlateCalculator = false }
                        }
                    }
            }
            .environmentObject(settingsStore)
            .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showReplaceSheet) {
            NavigationStack {
                ExerciseSingleSelectionView(exerciseGroups: ExerciseStore.splitIntoMuscleGroups(exercises: exerciseStore.shownExercises)) { exercise in
                    self.workoutExercise.exerciseUuid = exercise.uuid
                    self.managedObjectContext.saveOrCrash()
                    self.showReplaceSheet = false
                }
                .navigationTitle("Replace")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(role: .close) { self.showReplaceSheet = false }
                    }
                }
            }
        }
        .sheet(isPresented: $showWorkingWeight) {
            WorkingWeightSheet(title: exercise?.title ?? "", oneRepMax: estimatedOneRepMax, onRecalculate: { self.useWholeHistory.toggle() }) { warmUp, working in
                for case let set as WorkoutSet in self.workoutExercise.workoutSets ?? [] where !set.isCompleted {
                    set.weightValue = set.tagValue == .warmUp ? warmUp : working
                    if set.repetitions == nil { set.repetitionsValue = set.minTargetRepetitionsValue ?? 5 }
                }
                self.managedObjectContext.saveOrCrash()
                self.showWorkingWeight = false
            }
            .environmentObject(settingsStore)
            .presentationDetents([.height(510), .large])
            .presentationBackground(DS.card)
            .presentationCornerRadius(36)
        }
        .onAppear {
            self.select(set: self.firstUncompletedSet, forceNoAnimation: true)
        }
        .onDisappear {
            self.managedObjectContext.saveOrCrash()
        }
    }
    
    private func addSet() {
        let workoutSet = WorkoutSet.create(context: self.workoutExercise.managedObjectContext!)
        workoutSet.workoutExercise = self.workoutExercise
        self.select(set: self.firstUncompletedSet)
        if !self.isCurrentWorkout {
            // don't allow uncompleted sets if not in current workout
            workoutSet.isCompleted = true
        }
        self.managedObjectContext.saveOrCrash()
    }
}

private extension View {
    /// a row inside a card that is made of several list rows
    func cardRow() -> some View {
        self
            .listRowBackground(DS.card.padding(.horizontal, DS.screenPadding))
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 0, leading: DS.screenPadding, bottom: 0, trailing: DS.screenPadding))
    }
}

/// Suggests the warm-up and the working weight from the estimated one rep max.
struct WorkingWeightSheet: View {
    @EnvironmentObject var settingsStore: SettingsStore
    @Environment(\.dismiss) private var dismiss
    
    let title: String
    let oneRepMax: Double? // kg
    var onRecalculate: (() -> Void)? = nil
    let onApply: (_ warmUp: Double, _ working: Double) -> Void
    
    @State private var expanded: Int?
    
    private func rounded(_ weight: Double) -> Double {
        let unit = settingsStore.weightUnit
        let value = WeightUnit.convert(weight: weight, from: .metric, to: unit)
        let step = unit.barbellIncrement
        return WeightUnit.convert(weight: (value / step).rounded() * step, from: unit, to: .metric)
    }
    
    private func weightColumn(_ weight: Double?, _ caption: String) -> some View {
        VStack(spacing: 4) {
            Text(weight.map { WeightUnit.format(weight: $0, from: .metric, to: settingsStore.weightUnit) } ?? "—")
                .font(.title.bold())
                .foregroundColor(DS.ink)
            Text(caption.localized)
                .font(.footnote)
                .foregroundColor(DS.sub)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
    }
    
    private func infoRow(_ index: Int, _ systemImage: String, _ title: String, _ text: String) -> some View {
        Button { withAnimation { expanded = expanded == index ? nil : index } } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    Image(systemName: systemImage).font(.subheadline).foregroundColor(DS.sub)
                    Text(title.localized).font(.subheadline.weight(.semibold)).foregroundColor(DS.ink).lineLimit(1)
                    Spacer(minLength: 0)
                    Image(systemName: expanded == index ? "chevron.down" : "chevron.right").font(.footnote.weight(.semibold)).foregroundColor(DS.sub)
                }
                if expanded == index {
                    Text(text.localized).font(.footnote).foregroundColor(DS.sub).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(DS.chip, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
    }
    
    var body: some View {
        let warmUp = oneRepMax.map { rounded($0 * 0.5) }
        let working = oneRepMax.map { rounded($0 * 0.75) }
        ScrollView {
        VStack(spacing: 14) {
            HStack {
                DSCircleButton(systemImage: "chevron.left") { self.dismiss() }
                Spacer()
                VStack(spacing: 1) {
                    Text("Working Weight Setup").font(.headline).foregroundColor(DS.ink)
                    Text(title).font(.caption).foregroundColor(DS.sub).lineLimit(1)
                }
                Spacer()
                DSCircleButton(systemImage: "xmark") { self.dismiss() }
            }
            HStack(spacing: 0) {
                weightColumn(warmUp, "Warm-up weight\n(50% of 1RM)")
                DS.line.frame(width: 0.5, height: 64)
                weightColumn(working, "Working weight\n(75% of 1RM)")
            }
            .padding(.vertical, 6)
            if oneRepMax == nil {
                Text("Do a few sets of the exercise first, then the weights can be calculated.")
                    .font(.footnote).foregroundColor(DS.sub).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            infoRow(0, "dumbbell.fill", "Weight calculation formula", "The one rep max (1RM) is estimated from your best recent set with the Brzycki formula: weight × 36 / (37 − reps).")
            infoRow(1, "exclamationmark.triangle.fill", "Progressive overload tips", "Add a little weight or one repetition when you complete all sets with good technique.")
            DSPrimaryButton(title: "Calculate Sets".localized, isEnabled: oneRepMax != nil) {
                if let warmUp = warmUp, let working = working { self.onApply(warmUp, working) }
            }
            if let onRecalculate = onRecalculate {
                Button(action: onRecalculate) {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.triangle.2.circlepath").font(.caption)
                        Text("Recalculate").font(.footnote)
                    }
                    .foregroundColor(DS.ink)
                    .padding(.horizontal, 12)
                    .frame(height: 30)
                    .background(DS.chip, in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 16)
        }
        .scrollBounceBehavior(.basedOnSize)
    }
}

#if DEBUG
struct WorkoutExerciseDetailView_Previews : PreviewProvider {
    static var previews: some View {
        NavigationStack {
            WorkoutExerciseDetailView(workoutExercise: MockWorkoutData.metricRandom.workoutExercise)
                .mockEnvironment(weightUnit: .metric)
        }
    }
}
#endif
