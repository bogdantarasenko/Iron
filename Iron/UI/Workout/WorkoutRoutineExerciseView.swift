//
//  WorkoutRoutineExerciseView.swift
//  Iron
//
//  Created by Karim Abou Zeid on 21.03.20.
//  Copyright © 2020 Karim Abou Zeid Software. All rights reserved.
//

import SwiftUI
import WorkoutDataKit

struct WorkoutRoutineExerciseView: View {
    @Environment(\.managedObjectContext) var managedObjectContext
    @Environment(\.editMode) var editMode
    @EnvironmentObject var settingsStore: SettingsStore
    @EnvironmentObject var exerciseStore: ExerciseStore
    
    @ObservedObject var workoutRoutineExercise: WorkoutRoutineExercise
    @State private var selectedWorkoutRoutineSet: WorkoutRoutineSet? = nil
    
    @State private var workoutRoutineExerciseCommentInput: String? = nil
    private var workoutRoutineExerciseComment: Binding<String> {
        Binding(
            get: {
                self.workoutRoutineExerciseCommentInput ?? self.workoutRoutineExercise.comment ?? ""
            },
            set: { newValue in
                self.workoutRoutineExerciseCommentInput = newValue
            }
        )
    }
    private func adjustAndSaveWorkoutRoutineExerciseCommentInput() {
        guard let newValue = workoutRoutineExerciseCommentInput?.trimmingCharacters(in: .whitespacesAndNewlines) else { return }
        workoutRoutineExerciseCommentInput = newValue
        workoutRoutineExercise.comment = newValue.isEmpty ? nil : newValue
        self.managedObjectContext.saveOrCrash()
    }
    
    private func workoutRoutineSets(for workoutRoutineExercise: WorkoutRoutineExercise) -> [WorkoutRoutineSet] {
        workoutRoutineExercise.workoutRoutineSets?.array as? [WorkoutRoutineSet] ?? []
    }
    
    private func indexedWorkoutRoutineSets(for workoutRoutineExercise: WorkoutRoutineExercise) -> [(Int, WorkoutRoutineSet)] {
        workoutRoutineSets(for: workoutRoutineExercise).enumerated().map { ($0 + 1, $1) }
    }
    
    private func select(set: WorkoutRoutineSet?) {
        // reset the temporary state of the set editor
        editorRepetitionsMin = nil
        editorRepetitionsMax = nil
        
        // only animate if we would show/hide the editor
        if set == nil && selectedWorkoutRoutineSet != nil || set != nil && selectedWorkoutRoutineSet == nil {
            withAnimation {
                selectedWorkoutRoutineSet = set
            }
        } else {
            selectedWorkoutRoutineSet = set
        }
    }
    
    private var workoutRoutineSets: some View {
        ForEach(indexedWorkoutRoutineSets(for: workoutRoutineExercise), id: \.1.id) { (index, workoutRoutineSet) in
            WorkoutRoutineSetCell(workoutRoutineSet: workoutRoutineSet, index: index, isSelected: self.selectedWorkoutRoutineSet == workoutRoutineSet)
                .contentShape(Rectangle())
                .onTapGesture {
                    guard self.editMode?.wrappedValue != .active else { return }
                    if self.selectedWorkoutRoutineSet?.hasChanges ?? false {
                        self.managedObjectContext.saveOrCrash()
                    }
                    if self.selectedWorkoutRoutineSet == workoutRoutineSet {
                        self.select(set: nil)
                    } else {
                        self.select(set: workoutRoutineSet)
                    }
            }
        }
        .onDelete { offsets in
            let workoutRoutineSets = self.workoutRoutineSets(for: self.workoutRoutineExercise)
            for i in offsets {
                let workoutRoutineSet = workoutRoutineSets[i]
                self.managedObjectContext.delete(workoutRoutineSet)
                workoutRoutineSet.workoutRoutineExercise?.removeFromWorkoutRoutineSets(workoutRoutineSet)
            }
            self.managedObjectContext.saveOrCrash()
        }
        .onMove { source, destination in
            var workoutRoutineSets = self.workoutRoutineSets(for: self.workoutRoutineExercise)
            workoutRoutineSets.move(fromOffsets: source, toOffset: destination)
            self.workoutRoutineExercise.workoutRoutineSets = NSOrderedSet(array: workoutRoutineSets)
            self.managedObjectContext.saveOrCrash()
        }
    }
    
    private var addSetButton: some View {
        Button(action: {
            // get the lastSet before adding a new set
            let lastSet = self.workoutRoutineExercise.workoutRoutineSets?.lastObject as? WorkoutRoutineSet
            
            let workoutRoutineSet = WorkoutRoutineSet.create(context: self.managedObjectContext)
            workoutRoutineSet.workoutRoutineExercise = self.workoutRoutineExercise
            
            if let previousSet = lastSet {
                workoutRoutineSet.minRepetitionsValue = previousSet.minRepetitionsValue
                workoutRoutineSet.maxRepetitionsValue = previousSet.maxRepetitionsValue
                workoutRoutineSet.weightValue = previousSet.weightValue
            } else {
                workoutRoutineSet.minRepetitionsValue = 5
                workoutRoutineSet.maxRepetitionsValue = 5
            }
            
            self.managedObjectContext.saveOrCrash()
        }) {
            HStack {
                Image(systemName: "plus")
                Text("Add Set")
            }
        }
    }
    
    @State private var editorRepetitionsMin: Int16?
    @State private var editorRepetitionsMax: Int16?
    private var workoutRoutineSetEditor: some View {
        let sets = self.workoutRoutineSets(for: self.workoutRoutineExercise)
        
        return VStack(spacing: 0) {
            WorkoutRoutineSetEditor(
                workoutRoutineSet: self.selectedWorkoutRoutineSet!,
                overwriteRepetitionsMin: $editorRepetitionsMin,
                overwriteRepetitionsMax: $editorRepetitionsMax,
                showNext: self.selectedWorkoutRoutineSet! != sets.last,
                onDone: {
                    self.managedObjectContext.saveOrCrash()
                    
                    if let index = sets.firstIndex(of: self.selectedWorkoutRoutineSet!), index + 1 < sets.count {
                        self.select(set: sets[index + 1])
                    } else {
                        self.select(set: nil)
                    }
            })
        }
        .glassEffect(.regular, in: .rect(cornerRadius: 28))
        .padding(.horizontal, 8)
        .padding(.bottom, 8)
        .transition(AnyTransition.move(edge: .bottom).combined(with: .opacity))
    }
    
    var body: some View {
        List {
            Section {
                TextField("Comment", text: workoutRoutineExerciseComment, onEditingChanged: { isEditingTextField in
                    if !isEditingTextField {
                        self.adjustAndSaveWorkoutRoutineExerciseCommentInput()
                    }
                })
                
                workoutRoutineSets
                addSetButton
            }
        }
        .listStyle(.insetGrouped)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if selectedWorkoutRoutineSet != nil &&
                (self.workoutRoutineExercise.workoutRoutineSets?.contains(self.selectedWorkoutRoutineSet!) ?? false) &&
                editMode?.wrappedValue != .active {
                workoutRoutineSetEditor
            }
        }
        .navigationTitle(Text(workoutRoutineExercise.exercise(in: exerciseStore.exercises)?.title ?? ""))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if let exercise = workoutRoutineExercise.exercise(in: exerciseStore.exercises) {
                    NavigationLink(destination: ExerciseDetailView(exercise: exercise)) {
                        Label("Exercise Info", systemImage: "info.circle")
                    }
                }
                EditButton()
            }
        }
        .onDisappear {
            self.managedObjectContext.saveOrCrash()
        }
    }
}

#if DEBUG
struct WorkoutRoutineExerciseView_Previews: PreviewProvider {
    static var previews: some View {
        WorkoutRoutineExerciseView(workoutRoutineExercise: MockWorkoutData.metric.workoutRoutineExercise)
            .mockEnvironment(weightUnit: .metric)
    }
}
#endif
