//
//  SessionContentView.swift
//  SwiftUI Playground
//
//  Created by Karim Abou Zeid on 19.06.19.
//  Copyright © 2019 Karim Abou Zeid. All rights reserved.
//

import SwiftUI
import WorkoutDataKit

struct ContentView : View {
    @EnvironmentObject private var sceneState: SceneState
    
    @State private var restoreResult: IdentifiableHolder<Result<Void, Error>>?
    @State private var restoreBackupData: IdentifiableHolder<Data>?
    
    var body: some View {
        tabView
            .onReceive(NotificationCenter.default.publisher(for: Notification.Name.RestoreFromBackup)) { output in
                guard let backupData = output.userInfo?[restoreFromBackupDataUserInfoKey] as? Data else { return }
                self.restoreBackupData = IdentifiableHolder(value: backupData)
            }
            .restoreBackupConfirmationDialog(item: $restoreBackupData, context: WorkoutDataStorage.shared.persistentContainer.viewContext, exerciseStore: ExerciseStore.shared, data: { $0 }) { result in
                self.restoreResult = IdentifiableHolder(value: result)
            }
            .alert(item: $restoreResult) { restoreResultHolder in
                RestoreActionSheet.restoreResultAlert(restoreResult: restoreResultHolder.value)
            }
    }
    
    private var tabView: some View {
        TabView(selection: $sceneState.selectedTab) {
            Tab("Feed", systemImage: "house", value: SceneState.Tab.feed) {
                FeedView()
            }
            
            Tab("History", systemImage: "clock", value: SceneState.Tab.history) {
                HistoryView()
            }
            
            Tab("Workout", systemImage: "plus.diamond", value: SceneState.Tab.workout) {
                WorkoutTab()
            }
            
            Tab("Exercises", systemImage: "tray.full", value: SceneState.Tab.exercises) {
                ExerciseMuscleGroupsView()
            }
            
            Tab("Settings", systemImage: "gear", value: SceneState.Tab.settings) {
                SettingsView()
            }
        }
        .productionEnvironment()
    }
}

private extension View {
    func productionEnvironment() -> some View {
        self
            .environmentObject(SettingsStore.shared)
            .environmentObject(RestTimerStore.shared)
            .environmentObject(ExerciseStore.shared)
            .environment(\.managedObjectContext, WorkoutDataStorage.shared.persistentContainer.viewContext)
    }
}

#if DEBUG
struct ContentView_Previews : PreviewProvider {
    static var previews: some View {
        ContentView()
            .mockEnvironment(weightUnit: .metric)
    }
}
#endif
