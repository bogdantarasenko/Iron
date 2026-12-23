//
//  WorkoutRoutineView.swift
//  Iron
//
//  Created by Karim Abou Zeid on 21.03.20.
//  Copyright © 2020 Karim Abou Zeid Software. All rights reserved.
//

import SwiftUI
import WorkoutDataKit

struct WorkoutRoutineView: View {
    @EnvironmentObject var exerciseStore: ExerciseStore
    @Environment(\.managedObjectContext) var managedObjectContext
    
    @ObservedObject var workoutRoutine: WorkoutRoutine
    
    @State private var showExerciseSelector = false
    
    @State private var workoutRoutineTitleInput: String? = nil
    private var workoutRoutineTitle: Binding<String> {
        Binding(
            get: {
                self.workoutRoutineTitleInput ?? self.workoutRoutine.title ?? ""
            },
            set: { newValue in
                self.workoutRoutineTitleInput = newValue
            }
        )
    }
    private func adjustAndSaveWorkoutRoutineTitleInput() {
        guard let newValue = workoutRoutineTitleInput?.trimmingCharacters(in: .whitespacesAndNewlines) else { return }
        workoutRoutineTitleInput = newValue
        workoutRoutine.title = newValue.isEmpty ? nil : newValue
        self.managedObjectContext.saveOrCrash()
    }
    
    @State private var workoutRoutineCommentInput: String? = nil
    private var workoutRoutineComment: Binding<String> {
        Binding(
            get: {
                self.workoutRoutineCommentInput ?? self.workoutRoutine.comment ?? ""
            },
            set: { newValue in
                self.workoutRoutineCommentInput = newValue
            }
        )
    }
    private func adjustAndSaveWorkoutRoutineCommentInput() {
        guard let newValue = workoutRoutineCommentInput?.trimmingCharacters(in: .whitespacesAndNewlines) else { return }
        workoutRoutineCommentInput = newValue
        workoutRoutine.comment = newValue.isEmpty ? nil : newValue
        self.managedObjectContext.saveOrCrash()
    }
    
    private var workoutRoutineExercises: [WorkoutRoutineExercise] {
        workoutRoutine.workoutRoutineExercises?.array as? [WorkoutRoutineExercise] ?? []
    }
    
    /// the weekdays starting with the first day of the week of the user
    private var orderedWeekdays: [Int] {
        let first = Calendar.current.firstWeekday
        return (0..<7).map { (first - 1 + $0) % 7 + 1 }
    }
    
    private func isInSuperset(_ workoutRoutineExercise: WorkoutRoutineExercise) -> Bool {
        let exercises = workoutRoutineExercises
        guard let index = exercises.firstIndex(of: workoutRoutineExercise) else { return false }
        return workoutRoutineExercise.supersetWithNext && index < exercises.count - 1 || index > 0 && exercises[index - 1].supersetWithNext
    }
    
    private var exerciseSelectorSheet: some View {
        AddExercisesSheet(
            exercises: exerciseStore.shownExercises,
            recentExercises: AddExercisesSheet.loadRecentExercises(context: managedObjectContext, exercises: exerciseStore.shownExercises),
            onAdd: { selection in
                for exercise in selection {
                    let workoutRoutineExercise = WorkoutRoutineExercise.create(context: self.managedObjectContext)
                    workoutRoutineExercise.workoutRoutine = self.workoutRoutine
                    workoutRoutineExercise.exerciseUuid = exercise.uuid
                    // TODO: add default sets?
                }
                self.managedObjectContext.saveOrCrash()
            }
        )
    }
    
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var settingsStore: SettingsStore
    
    @State private var showDetailsEditor = false
    @State private var editedExercise: WorkoutRoutineExercise?
    
    private enum ScheduleMode { case weekdays, interval }
    
    /// the weekdays that were chosen before the schedule was switched to an interval, to bring them back
    @State private var previousWeekdays = Set<Int>()
    
    private var scheduleMode: Binding<ScheduleMode> {
        Binding(get: { workoutRoutine.intervalDays != nil ? .interval : .weekdays }, set: {
            if $0 == .interval {
                guard workoutRoutine.intervalDays == nil else { return }
                previousWeekdays = workoutRoutine.weekdayValues
                workoutRoutine.intervalDays = 2
            } else {
                guard workoutRoutine.intervalDays != nil else { return }
                workoutRoutine.weekdayValues = previousWeekdays
            }
            managedObjectContext.saveOrCrash()
        })
    }
    
    private func sets(_ routineExercise: WorkoutRoutineExercise) -> [WorkoutRoutineSet] {
        routineExercise.workoutRoutineSets?.array as? [WorkoutRoutineSet] ?? []
    }
    
    private func repsTitle(_ set: WorkoutRoutineSet, isTimeBased: Bool) -> String {
        let reps = WorkoutRoutineSetCell.repetitionIntervalString(minRepetitions: set.minRepetitions?.intValue, maxRepetitions: set.maxRepetitions?.intValue) ?? "—"
        return reps + " " + (isTimeBased ? "sec" : "reps").localized
    }
    
    private func addSet(to routineExercise: WorkoutRoutineExercise) {
        let last = sets(routineExercise).last
        let set = WorkoutRoutineSet.create(context: managedObjectContext)
        set.workoutRoutineExercise = routineExercise
        set.minRepetitionsValue = last?.minRepetitionsValue ?? 8
        set.maxRepetitionsValue = last?.maxRepetitionsValue ?? 12
        set.weightValue = last?.weightValue
        workoutRoutine.objectWillChange.send()
        managedObjectContext.saveOrCrash()
    }
    
    private func exerciseCard(_ routineExercise: WorkoutRoutineExercise) -> some View {
        let exercise = routineExercise.exercise(in: exerciseStore.exercises)
        let isCardio = exercise?.isTimeBased ?? false
        return VStack(spacing: 2) {
            HStack(spacing: 12) {
                ExerciseThumbnail(exercise: exercise)
                VStack(alignment: .leading, spacing: 2) {
                    Text(exercise?.title ?? "Unknown Exercise".localized).font(.headline).foregroundColor(DS.ink).lineLimit(1)
                    (Text((isCardio ? "Cardio" : "Strength").localized).foregroundColor(isCardio ? DS.green : DS.red) + Text("  •  " + Plural.setsShort(sets(routineExercise).count)).foregroundColor(DS.sub))
                        .font(.caption)
                }
                Spacer(minLength: 0)
                Menu {
                    Button("Edit Sets", systemImage: "pencil") { self.editedExercise = routineExercise }
                    if routineExercise != workoutRoutineExercises.last {
                        Button(routineExercise.supersetWithNext ? "Remove Superset" : "Superset with Next", systemImage: "link") {
                            routineExercise.supersetWithNext.toggle()
                            self.workoutRoutine.objectWillChange.send()
                            self.managedObjectContext.saveOrCrash()
                        }
                    }
                    Button("Delete", systemImage: "trash", role: .destructive) {
                        self.managedObjectContext.delete(routineExercise)
                        self.workoutRoutine.removeFromWorkoutRoutineExercises(routineExercise)
                        self.managedObjectContext.saveOrCrash()
                    }
                } label: {
                    DSDot { Image(systemName: "ellipsis").font(.footnote).foregroundColor(DS.sub) }
                }
            }
            .padding(.bottom, 6)
            ForEach(Array(sets(routineExercise).enumerated()), id: \.element.id) { index, set in
                HStack(spacing: 0) {
                    DSDot { Text("\(index + 1)").font(.subheadline).foregroundColor(DS.ink) }
                    Spacer(minLength: 4)
                    DSChip(text: set.weightValue.map { WeightUnit.format(weight: $0, from: .metric, to: settingsStore.weightUnit) } ?? "—")
                    Spacer(minLength: 4)
                    Text("×").font(.title3).foregroundColor(DS.faint)
                    Spacer(minLength: 4)
                    DSChip(text: repsTitle(set, isTimeBased: isCardio))
                    Spacer(minLength: 4)
                    Button {
                        self.managedObjectContext.delete(set)
                        routineExercise.removeFromWorkoutRoutineSets(set)
                        self.workoutRoutine.objectWillChange.send()
                        self.managedObjectContext.saveOrCrash()
                    } label: {
                        DSDot(background: DS.redTint) { Text("–").font(.system(size: 18, weight: .bold)).foregroundColor(DS.red) }
                    }
                    .buttonStyle(.plain)
                }
                .padding(.vertical, 5)
                .contentShape(Rectangle())
                .onTapGesture { self.editedExercise = routineExercise }
            }
            DSDivider().padding(.top, 4)
            HStack {
                Color.clear.frame(width: 32, height: 32)
                Spacer()
                Text("Add a Set").font(.subheadline).foregroundColor(DS.sub)
                Spacer()
                DSDot { Image(systemName: "plus").font(.footnote.weight(.semibold)).foregroundColor(DS.ink) }
            }
            .padding(.top, 8)
            .contentShape(Rectangle())
            .onTapGesture { self.addSet(to: routineExercise) }
        }
        .dsCard(padding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14))
    }
    
    /// consecutive exercises that are connected to a superset
    private var groups: [[WorkoutRoutineExercise]] {
        var groups = [[WorkoutRoutineExercise]]()
        var connect = false
        for routineExercise in workoutRoutineExercises {
            if connect, !groups.isEmpty { groups[groups.count - 1].append(routineExercise) } else { groups.append([routineExercise]) }
            connect = routineExercise.supersetWithNext
        }
        return groups
    }
    
    private var estimatedDuration: TimeInterval {
        WorkoutEstimate.duration(sets: workoutRoutine.numberOfSets + (workoutRoutine.includesWarmUp ? workoutRoutineExercises.count : 0))
    }
    
    private var volume: Double {
        workoutRoutineExercises.reduce(0) { total, routineExercise in
            total + sets(routineExercise).reduce(0) { $0 + ($1.weightValue ?? 0) * Double($1.minRepetitionsValue ?? 0) }
        }
    }
    
    var body: some View {
        VStack(spacing: 0) {
            DSNavBar(title: workoutRoutine.displayTitle) {
                DSCircleButton(systemImage: "chevron.left") { self.dismiss() }
            } trailing: {
                DSCircleButton(systemImage: "checkmark", prominent: true) {
                    self.managedObjectContext.saveOrCrash()
                    self.dismiss()
                }
            }
            .contentShape(Rectangle())
            .onLongPressGesture { self.showDetailsEditor = true }
            
            ScrollView {
                VStack(spacing: 12) {
                    DSSegmented(items: [(ScheduleMode.weekdays, "Days of the Week".localized), (ScheduleMode.interval, "Interval".localized)], selection: scheduleMode)
                    
                    if let interval = workoutRoutine.intervalDays {
                        DSStepper(text: String(format: "Every %lld days".localized, interval)) {
                            self.workoutRoutine.intervalDays = max(interval - 1, 1); self.managedObjectContext.saveOrCrash()
                        } onIncrement: {
                            self.workoutRoutine.intervalDays = min(interval + 1, 14); self.managedObjectContext.saveOrCrash()
                        }
                        .frame(height: 44)
                        Text(String(format: "The workout is suggested every %lld days.".localized, interval))
                            .font(.footnote).foregroundColor(DS.sub).multilineTextAlignment(.center).padding(.horizontal, 44)
                    } else {
                        HStack {
                            ForEach(orderedWeekdays, id: \.self) { weekday in
                                let isOn = workoutRoutine.weekdayValues.contains(weekday)
                                Button {
                                    var weekdays = self.workoutRoutine.weekdayValues
                                    if isOn { weekdays.remove(weekday) } else { weekdays.insert(weekday) }
                                    self.workoutRoutine.weekdayValues = weekdays
                                    self.managedObjectContext.saveOrCrash()
                                } label: {
                                    Text(Calendar.current.veryShortStandaloneWeekdaySymbols[weekday - 1])
                                        .font(isOn ? .callout.weight(.semibold) : .callout)
                                        .foregroundColor(isOn ? DS.onAccent : DS.ink)
                                        .frame(width: 44, height: 44)
                                        .background(isOn ? DS.accent : DS.card, in: Circle())
                                }
                                .buttonStyle(.plain)
                                .frame(maxWidth: .infinity)
                            }
                        }
                        Text("The workout is suggested on the days of the week you choose.")
                            .font(.footnote).foregroundColor(DS.sub).multilineTextAlignment(.center).padding(.horizontal, 44)
                    }
                    
                    DSStats(items: [
                        ("Calories", "\(WorkoutEstimate.kcal(duration: estimatedDuration))"),
                        ("Time", WorkoutEstimate.durationString(estimatedDuration)),
                        ("Volume", volume > 0 ? WeightUnit.format(weight: volume, from: .metric, to: settingsStore.weightUnit) : "—"),
                    ])
                    
                    VStack(alignment: .leading, spacing: 6) {
                        Toggle(isOn: Binding(get: { self.workoutRoutine.includesWarmUp }, set: {
                            self.workoutRoutine.includesWarmUp = $0
                            self.managedObjectContext.saveOrCrash()
                        })) {
                            Text("Warm-Up").font(.title3.weight(.semibold)).foregroundColor(DS.ink)
                        }
                        Text("Warm-up set before every exercise").font(.caption).foregroundColor(DS.sub)
                    }
                    .dsCard(padding: EdgeInsets(top: 14, leading: 14, bottom: 14, trailing: 14))
                    
                    ForEach(Array(groups.enumerated()), id: \.offset) { _, group in
                        if group.count > 1 {
                            HStack(spacing: 6) {
                                ZStack {
                                    DS.accent.frame(width: 1.5)
                                    Text("Superset")
                                        .font(.caption2.weight(.bold)).textCase(.uppercase).foregroundColor(DS.onAccent)
                                        .padding(.horizontal, 8).padding(.vertical, 2)
                                        .background(DS.accent, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                        .fixedSize()
                                        .rotationEffect(.degrees(-90))
                                }
                                .frame(width: 14)
                                .padding(.vertical, 24)
                                VStack(spacing: 10) {
                                    ForEach(group) { exerciseCard($0) }
                                }
                            }
                            .padding(.leading, -8)
                        } else if let routineExercise = group.first {
                            exerciseCard(routineExercise)
                        }
                    }
                }
                .padding(.horizontal, DS.screenPadding)
                .padding(.top, 4)
                .padding(.bottom, 90)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            DSPrimaryButton(title: "Add an Exercise".localized, systemImage: "plus") { self.showExerciseSelector = true }
                .padding(.horizontal, 24)
                .padding(.bottom, 8)
        }
        .dsScreen()
        .sheet(isPresented: $showExerciseSelector) { self.exerciseSelectorSheet }
        .sheet(item: $editedExercise) { routineExercise in
            NavigationStack {
                WorkoutRoutineExerciseView(workoutRoutineExercise: routineExercise)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(role: .close) { self.editedExercise = nil }
                        }
                    }
            }
            .environmentObject(exerciseStore)
            .environmentObject(settingsStore)
            .environment(\.managedObjectContext, managedObjectContext)
        }
        .alert("Edit Workout", isPresented: $showDetailsEditor) {
            TextField("Title", text: workoutRoutineTitle)
            TextField("Comment", text: workoutRoutineComment)
            Button("Done") {
                self.adjustAndSaveWorkoutRoutineTitleInput()
                self.adjustAndSaveWorkoutRoutineCommentInput()
            }
        }
    }
}

#if DEBUG
struct WorkoutRoutineView_Previews: PreviewProvider {
    static var previews: some View {
        NavigationStack {
            WorkoutRoutineView(workoutRoutine: MockWorkoutData.metric.workoutRoutine)
                .mockEnvironment(weightUnit: .metric)
        }
    }
}
#endif
