//
//  CustomExercisesView.swift
//  Iron
//
//  Created by Karim Abou Zeid on 17.09.19.
//  Copyright © 2019 Karim Abou Zeid Software. All rights reserved.
//

import SwiftUI
import CoreData
import WorkoutDataKit

struct CustomExercisesView: View {
    @Environment(\.managedObjectContext) var managedObjectContext
    @EnvironmentObject var settingsStore: SettingsStore
    @EnvironmentObject var exerciseStore: ExerciseStore
    
    @State private var activeSheet: SheetType?
    
    private enum SheetType: Identifiable {
        case createCustomExercise
        
        var id: Self { self }
    }
    
    private func sheetView(type: SheetType) -> AnyView {
        switch type {
        case .createCustomExercise:
            return CreateCustomExerciseSheet()
                .environmentObject(exerciseStore)
                .typeErased
        }
    }
    
    @State private var offsetsToDelete: IndexSet?
    
    private func deleteAtOffsets(offsets: IndexSet) {
        for i in offsets {
            assert(self.exerciseStore.customExercises[i].isCustom)
            let uuid = self.exerciseStore.customExercises[i].uuid
            self.deleteWorkoutExercises(with: uuid)
            self.exerciseStore.deleteCustomExercise(with: uuid)
        }
        self.managedObjectContext.saveOrCrash()
    }
    
    var body: some View {
        List {
            ForEach(exerciseStore.customExercises, id: \.id) { exercise in
                NavigationLink(exercise.title, destination: ExerciseDetailView(exercise: exercise)
                    .environmentObject(self.settingsStore))
            }
            .onDelete { offsets in
                self.offsetsToDelete = offsets
            }
            Button(action: {
                self.activeSheet = .createCustomExercise
            }) {
                HStack {
                    Image(systemName: "plus")
                    Text("Create Exercise")
                }
            }
        }
        .listStyle(.insetGrouped)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                EditButton()
            }
        }
        .sheet(item: $activeSheet, content: { type in
            self.sheetView(type: type)
        })
        .confirmationDialog("This cannot be undone.", isPresented: Binding(isPresenting: $offsetsToDelete), titleVisibility: .visible, presenting: offsetsToDelete) { offsets in
            Button("Delete", role: .destructive) {
                self.deleteAtOffsets(offsets: offsets)
            }
        } message: { _ in
            Text("Warning: Any set belonging to this exercise will be deleted.")
        }
    }
    
    private func deleteWorkoutExercises(with uuid: UUID) {
        let request: NSFetchRequest<WorkoutExercise> = WorkoutExercise.fetchRequest()
        request.predicate = NSPredicate(format: "\(#keyPath(WorkoutExercise.exerciseUuid)) == %@", uuid as CVarArg)
        guard let workoutExercises = try? managedObjectContext.fetch(request) else { return }
        workoutExercises.forEach { managedObjectContext.delete($0) }
    }
}

#if DEBUG
struct CustomExercisesView_Previews: PreviewProvider {
    static var previews: some View {
        CustomExercisesView()
            .mockEnvironment(weightUnit: .metric)
    }
}
#endif
