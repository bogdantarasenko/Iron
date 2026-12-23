//
//  CreateCustomExerciseSheet.swift
//  Iron
//
//  Created by Karim Abou Zeid on 23.09.19.
//  Copyright © 2019 Karim Abou Zeid Software. All rights reserved.
//

import SwiftUI
import WorkoutDataKit

struct CreateCustomExerciseSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var exerciseStore: ExerciseStore
    @State private var exerciseValues: EditCustomExerciseView.ExerciseValues
    
    private let onCreate: (Exercise) -> Void
    
    init(title: String = "", onCreate: @escaping (Exercise) -> Void = { _ in }) {
        _exerciseValues = State(initialValue: .init(title: title, description: "", muscles: Set(), type: .other))
        self.onCreate = onCreate
    }
    
    /// Prefills the sheet with the values of an existing exercise.
    init(copying exercise: Exercise, onCreate: @escaping (Exercise) -> Void = { _ in }) {
        let primaryMuscle = exercise.primaryMuscle.map { EditCustomExerciseView.ExerciseValues.ExerciseMuscle(type: .primary, muscle: $0) }
        let secondaryMuscle = exercise.secondaryMuscle.map { EditCustomExerciseView.ExerciseValues.ExerciseMuscle(type: .secondary, muscle: $0) }
        _exerciseValues = State(initialValue: .init(title: String(format: "%@ Copy".localized, exercise.title), description: exercise.description ?? "", muscles: Set(primaryMuscle + secondaryMuscle), type: exercise.type, steps: exercise.steps.joined(separator: "\n"), isTimeBased: exercise.isTimeBased))
        self.onCreate = onCreate
    }
    
    private var canSave: Bool {
        let title = exerciseValues.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return false }
        guard !exerciseStore.exercises.contains(where: { $0.title == title }) else { return false }
        // TODO: and at least one muscle
        return true
    }
    
    private var saveButton: some View {
        Button("Save") {
            let title = self.exerciseValues.title.trimmingCharacters(in: .whitespacesAndNewlines)
            let description = self.exerciseValues.description.trimmingCharacters(in: .whitespacesAndNewlines)
            let primaryMuscle = self.exerciseValues.muscles
                .map { $0 }
                .filter { $0.type == .primary }
                .sorted { $0.shortDisplayTitle < $1.shortDisplayTitle }
                .map { $0.muscle }
            let secondaryMuscle = self.exerciseValues.muscles
                .map { $0 }
                .filter { $0.type == .secondary }
                .sorted { $0.shortDisplayTitle < $1.shortDisplayTitle }
                .map { $0.muscle }
            self.exerciseStore.createCustomExercise(title: title, description: description.isEmpty ? nil : description, primaryMuscle: primaryMuscle, secondaryMuscle: secondaryMuscle, type: self.exerciseValues.type, steps: self.exerciseValues.stepList, isTimeBased: self.exerciseValues.isTimeBased)
            self.dismiss()
            if let exercise = self.exerciseStore.customExercises.first(where: { $0.title == title }) {
                self.onCreate(exercise)
            }
            
            // haptic feedback
            let feedbackGenerator = UINotificationFeedbackGenerator()
            feedbackGenerator.prepare()
            feedbackGenerator.notificationOccurred(.success)
        }.disabled(!canSave)
    }
    
    var body: some View {
        NavigationStack {
            EditCustomExerciseView(exerciseValues: $exerciseValues)
                .navigationTitle("New Exercise")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel", role: .cancel) {
                            self.dismiss()
                        }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        saveButton
                    }
                }
        }
    }
}
