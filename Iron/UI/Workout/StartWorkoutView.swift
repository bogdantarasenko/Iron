//
//  StartWorkoutView.swift
//  Sunrise Fit
//
//  Created by Karim Abou Zeid on 19.07.19.
//  Copyright © 2019 Karim Abou Zeid Software. All rights reserved.
//

import SwiftUI
import CoreData
import WorkoutDataKit
import os.log

struct StartWorkoutView: View {
    @Environment(\.managedObjectContext) var managedObjectContext
    
    @State private var quote = Quotes.quotes.randomElement()
    
    @State private var offsetsToDelete: IndexSet?
    
    @EnvironmentObject var exerciseStore: ExerciseStore
    
    @FetchRequest(fetchRequest: StartWorkoutView.fetchRequest) var workoutPlans
    
    private var todaysRoutines: [WorkoutRoutine] {
        workoutPlans
            .flatMap { $0.workoutRoutines?.array as? [WorkoutRoutine] ?? [] }
            .filter { $0.isPlanned(on: Date()) }
    }

    static var fetchRequest: NSFetchRequest<WorkoutPlan> {
        let request: NSFetchRequest<WorkoutPlan> = WorkoutPlan.fetchRequest()
        request.sortDescriptors = [NSSortDescriptor(keyPath: \WorkoutPlan.title, ascending: false)]
        return request
    }
    
    var body: some View {
        NavigationStack {
            List {
                Button {
                    Workout.create(context: self.managedObjectContext).startUnlessInProgress()
                } label: {
                    HStack {
                        Spacer()
                        Text("Start Workout").font(.headline)
                            .foregroundStyle(.black) // the accent color is white
                        Spacer()
                    }
                    .padding(6)
                }
                .listRowBackground(Color.clear)
                .listRowInsets(.init(top: 0, leading: 0, bottom: 0, trailing: 0))
                .buttonStyle(.glassProminent)
                
                if !todaysRoutines.isEmpty {
                    Section(header: Text("Planned for Today")) {
                        ForEach(todaysRoutines) { workoutRoutine in
                            Button {
                                workoutRoutine.createWorkout(context: self.managedObjectContext).startUnlessInProgress()
                            } label: {
                                HStack {
                                    VStack(alignment: .leading) {
                                        Text(workoutRoutine.displayTitle).font(.headline)
                                        Text(workoutRoutine.subtitle(in: self.exerciseStore.exercises))
                                            .lineLimit(1)
                                            .foregroundColor(.secondary)
                                            .font(.caption)
                                    }
                                    Spacer()
                                    Image(systemName: "play.fill")
                                }
                            }
                        }
                    }
                }
                
                ForEach(workoutPlans) { workoutPlan in
                    Section {
                        WorkoutPlanCell(workoutPlan: workoutPlan)
                        WorkoutPlanRoutines(workoutPlan: workoutPlan)
                            .deleteDisabled(true)
                    }
                }
                .onDelete { offsets in
                    if self.needsConfirmBeforeDelete(offsets: offsets) {
                        self.offsetsToDelete = offsets
                    } else {
                        self.deleteAt(offsets: offsets)
                    }
                }
                
                Section(footer: Text("A workout plan groups routines, which are templates for your workouts. Tap a routine to start a workout from it.")) {
                    Button(action: {
                        self.newWorkoutPlan()
                    }) {
                        HStack {
                            Image(systemName: "plus")
                            Text("New Workout Plan")
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Workout")
            .toolbarTitleDisplayMode(.inlineLarge)
            .confirmationDialog("This cannot be undone.", isPresented: Binding(isPresenting: $offsetsToDelete), titleVisibility: .visible, presenting: offsetsToDelete) { offsets in
                Button("Delete Workout Plan", role: .destructive) {
                    self.deleteAt(offsets: offsets)
                }
            }
        }
    }
    
    private func newWorkoutPlan() {
        _ = WorkoutPlan.create(context: managedObjectContext)
        managedObjectContext.saveOrCrash()
    }
    
    /// Resturns `true` if at least one workout plan has workout routines
    private func needsConfirmBeforeDelete(offsets: IndexSet) -> Bool {
        for index in offsets {
            if workoutPlans[index].workoutRoutines?.count ?? 0 != 0 {
                return true
            }
        }
        return false
    }
    
    private func deleteAt(offsets: IndexSet) {
        let workoutPlans = self.workoutPlans
        for i in offsets {
            self.managedObjectContext.delete(workoutPlans[i])
        }
        self.managedObjectContext.saveOrCrash()
    }
}

private struct WorkoutPlanCell: View {
    @Environment(\.managedObjectContext) var managedObjectContext
    
    @ObservedObject var workoutPlan: WorkoutPlan
    
    var body: some View {
        NavigationLink(destination: WorkoutPlanView(workoutPlan: workoutPlan)) {
            VStack(alignment: .leading) {
                Text(workoutPlan.displayTitle).font(.headline)
            }
            .contextMenu {
                Button("Duplicate", systemImage: "doc.on.doc") {
                    _ = self.workoutPlan.duplicate(context: self.managedObjectContext)
                    self.managedObjectContext.saveOrCrash()
                }
                Button("Delete", systemImage: "trash", role: .destructive) {
                    self.managedObjectContext.delete(self.workoutPlan)
                    self.managedObjectContext.saveOrCrash()
                }
            }
        }
    }
}

private struct WorkoutPlanRoutines: View {
    @EnvironmentObject var settingsStore: SettingsStore
    @EnvironmentObject var exerciseStore: ExerciseStore
    
    @Environment(\.managedObjectContext) var managedObjectContext
    
    @ObservedObject var workoutPlan: WorkoutPlan
    
    private var workoutRoutines: [WorkoutRoutine] {
        workoutPlan.workoutRoutines?.array as? [WorkoutRoutine] ?? []
    }
    
    var body: some View {
        ForEach(workoutRoutines) { workoutRoutine in
            Button(action: {
                workoutRoutine.createWorkout(context: self.managedObjectContext).startUnlessInProgress()
            }) {
                VStack(alignment: .leading) {
                    Text(workoutRoutine.displayTitle).italic()
                    Text(workoutRoutine.subtitle(in: self.exerciseStore.exercises))
                        .lineLimit(1)
                        .foregroundColor(.secondary)
                        .font(.caption)
                }
            }
        }
    }
}

#if DEBUG
struct StartWorkoutView_Previews: PreviewProvider {
    static var previews: some View {
        Group {
            StartWorkoutView()
            
            StartWorkoutView()
                .environment(\.colorScheme, .dark)
            
            StartWorkoutView()
                .previewDevice(.init("iPhone SE"))
            
            StartWorkoutView()
                .previewDevice(.init("iPhone 11 Pro Max"))
        }
        .mockEnvironment(weightUnit: .metric)
    }
}
#endif
