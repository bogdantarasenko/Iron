//
//  AddExercisesSheet.swift
//  Sunrise Fit
//
//  Created by Karim Abou Zeid on 03.09.19.
//  Copyright © 2019 Karim Abou Zeid Software. All rights reserved.
//

import SwiftUI
import WorkoutDataKit
import CoreData

struct AddExercisesSheet: View {
    @Environment(\.dismiss) private var dismiss
    
    let onAdd: (Set<Exercise>) -> Void
    
    @ObservedObject private var filter: ExerciseGroupFilter
    
    @State private var exerciseSelectorSelection: Set<Exercise> = Set()
    
    @State private var showingCreateExerciseSheet = false
    
    init(exercises: [Exercise], recentExercises: [Exercise], onAdd: @escaping (Set<Exercise>) -> Void) {
        let recentExercisesGroup = ExerciseGroup(title: "Recent", exercises: recentExercises)
        let exerciseGroups = ExerciseStore.splitIntoMuscleGroups(exercises: exercises)
        self.filter = ExerciseGroupFilter(exerciseGroups: recentExercisesGroup.exercises.isEmpty ? exerciseGroups : [recentExercisesGroup] + exerciseGroups)
        self.onAdd = onAdd
    }
    
    private func resetAndDismiss() {
        self.dismiss()
        self.exerciseSelectorSelection.removeAll()
        self.filter.filter = ""
    }
    
    static func loadRecentExercises(context: NSManagedObjectContext, exercises: [Exercise], maxCount: Int = 7) -> [Exercise] {
        guard maxCount > 0 else { return [] }
        let request: NSFetchRequest<Workout> = Workout.fetchRequest()
        request.predicate = NSPredicate(format: "\(#keyPath(Workout.isCurrentWorkout)) != %@", NSNumber(booleanLiteral: true))
        request.sortDescriptors = [NSSortDescriptor(keyPath: \Workout.start, ascending: false)]
        guard let workouts = try? context.fetch(request) else { return [] }
        var recentExercises = [Exercise]()
        for workout in workouts {
            if let workoutExercises = workout.workoutExercises?.array as? [WorkoutExercise] {
                for workoutExercise in workoutExercises {
                    if let exercise = workoutExercise.exercise(in: exercises) {
                        if !recentExercises.contains(exercise) {
                            recentExercises.append(exercise)
                            if recentExercises.count >= maxCount {
                                return recentExercises
                            }
                        }
                    }
                }
            }
        }
        return recentExercises
    }
    
    private var searchText: String {
        filter.filter.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    
    /// Creates a custom exercise and adds it (together with the current selection)
    private var createExerciseButton: some View {
        Button(action: {
            self.showingCreateExerciseSheet = true
        }) {
            Label(searchText.isEmpty ? "Create Exercise" : "Create “\(searchText)”", systemImage: "plus")
                .lineLimit(1)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
        }
        .buttonStyle(.glass)
        .padding(.bottom, 8)
        .sheet(isPresented: $showingCreateExerciseSheet) {
            CreateCustomExerciseSheet(title: searchText) { exercise in
                self.onAdd(self.exerciseSelectorSelection.union([exercise]))
                self.resetAndDismiss()
            }
        }
    }
    
    var body: some View {
        NavigationStack {
            ExerciseMultiSelectionView(exerciseGroups: filter.exerciseGroups, selection: self.$exerciseSelectorSelection)
                .overlay {
                    if filter.exerciseGroups.isEmpty {
                        ContentUnavailableView.search(text: filter.filter)
                    }
                }
                .safeAreaInset(edge: .bottom) {
                    createExerciseButton
                }
                .searchable(text: $filter.filter, placement: .navigationBarDrawer(displayMode: .always))
                .navigationTitle("Add Exercises")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel", role: .cancel) {
                            self.resetAndDismiss()
                        }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Add") {
                            self.onAdd(self.exerciseSelectorSelection)
                            self.resetAndDismiss()
                        }
                        .disabled(self.exerciseSelectorSelection.isEmpty)
                    }
                }
        }
    }
}

struct AddExercisesSheet_Previews: PreviewProvider {
    static var previews: some View {
//        Color.clear.sheet(isPresented: .constant(true)) {
        AddExercisesSheet(
            exercises: ExerciseStore.shared.shownExercises,
            recentExercises: [],
            onAdd: { _ in }
        )
//        }
    }
}
