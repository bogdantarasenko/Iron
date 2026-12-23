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
    
    var body: some View {
        List {
            Section {
                TextField("Title", text: workoutRoutineTitle, onEditingChanged: { isEditingTextField in
                    if !isEditingTextField {
                        self.adjustAndSaveWorkoutRoutineTitleInput()
                    }
                })
                TextField("Comment", text: workoutRoutineComment, onEditingChanged: { isEditingTextField in
                    if !isEditingTextField {
                        self.adjustAndSaveWorkoutRoutineCommentInput()
                    }
                })
            }
            Section(header: Text("Schedule"), footer: Text("The workout is suggested on the days of the week you choose.")) {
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
                                .foregroundColor(isOn ? .black : .primary)
                                .frame(width: 40, height: 40)
                                .background(isOn ? Color.accentColor : Color(.tertiarySystemFill), in: Circle())
                        }
                        .buttonStyle(.plain)
                        .frame(maxWidth: .infinity)
                    }
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }
            Section(footer: Text("Adds a lighter warm-up set before the working sets of every exercise.")) {
                Toggle("Warm-Up", isOn: Binding(get: { self.workoutRoutine.includesWarmUp }, set: {
                    self.workoutRoutine.includesWarmUp = $0
                    self.managedObjectContext.saveOrCrash()
                }))
            }
            Section(header: Text("Exercises")) {
                ForEach(workoutRoutineExercises) { workoutRoutineExercise in
                    NavigationLink(destination: WorkoutRoutineExerciseView(workoutRoutineExercise: workoutRoutineExercise)) {
                        VStack(alignment: .leading) {
                            if isInSuperset(workoutRoutineExercise) {
                                Text("Superset")
                                    .font(.caption2.weight(.bold))
                                    .textCase(.uppercase)
                                    .foregroundColor(.black)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 1)
                                    .background(Color.accentColor, in: Capsule())
                            }
                            Text(workoutRoutineExercise.exercise(in: self.exerciseStore.exercises)?.title ?? "Unknown Exercise".localized)
                            workoutRoutineExercise.subtitle(isTimeBased: workoutRoutineExercise.exercise(in: self.exerciseStore.exercises)?.isTimeBased ?? false).map {
                                Text($0)
                                    .foregroundColor(.secondary)
                                    .font(.caption)
                            }
                        }
                    }
                    .swipeActions(edge: .leading) {
                        if workoutRoutineExercise != workoutRoutineExercises.last {
                            Button(workoutRoutineExercise.supersetWithNext ? "Split" : "Superset", systemImage: "link") {
                                workoutRoutineExercise.supersetWithNext.toggle()
                                self.workoutRoutine.objectWillChange.send()
                                self.managedObjectContext.saveOrCrash()
                            }
                        }
                    }
                }
                .onDelete { offsets in
                    let workoutRoutineExercises = self.workoutRoutineExercises
                    for i in offsets {
                        let workoutRoutineExercise = workoutRoutineExercises[i]
                        self.managedObjectContext.delete(workoutRoutineExercise)
                        workoutRoutineExercise.workoutRoutine?.removeFromWorkoutRoutineExercises(workoutRoutineExercise)
                    }
                    self.managedObjectContext.saveOrCrash()
                }
                .onMove { source, destination in
                    var workoutRoutineExercises = self.workoutRoutineExercises
                    workoutRoutineExercises.move(fromOffsets: source, toOffset: destination)
                    self.workoutRoutine.workoutRoutineExercises = NSOrderedSet(array: workoutRoutineExercises)
                    self.managedObjectContext.saveOrCrash()
                }

                Button(action: {
                    self.showExerciseSelector = true
                }) {
                    HStack {
                        Image(systemName: "plus")
                        Text("Add Exercises")
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(Text(workoutRoutine.displayTitle))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                EditButton()
            }
        }
        .sheet(isPresented: self.$showExerciseSelector) {
            self.exerciseSelectorSheet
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
