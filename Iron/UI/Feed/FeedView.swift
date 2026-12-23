//
//  FeedView.swift
//  Sunrise Fit
//
//  Created by Karim Abou Zeid on 19.06.19.
//  Copyright © 2019 Karim Abou Zeid Software. All rights reserved.
//

import SwiftUI
import CoreData
import Combine
import WorkoutDataKit

struct FeedView : View {
    @EnvironmentObject var exerciseStore: ExerciseStore
    @ObservedObject private var pinnedChartsStore = PinnedChartsStore.shared
    
    @State private var activeSheet: SheetType?
    @State private var selectedWorkout: Workout?
    
    private enum SheetType: Identifiable {
        case pinnedChartSelector
        case pinnedChartEditor
        
        var id: Self { self }
    }
    
    private func sheetView(type: SheetType) -> AnyView {
        switch type {
        case .pinnedChartSelector:
            return PinnedChartSelectorSheet(exercises: self.exerciseStore.shownExercises) { pinnedChart in
                self.pinnedChartsStore.pinnedCharts.append(pinnedChart)
            }
            .environmentObject(self.pinnedChartsStore)
            .typeErased
        case .pinnedChartEditor:
            return PinnedChartEditSheet()
                .environmentObject(pinnedChartsStore)
                .environmentObject(exerciseStore)
                .typeErased
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ActivityCalendarViewCell(onSelectWorkout: { selectedWorkout = $0 })
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                }
                
                Section {
                    WorkoutGoalCell()
                }
                
                MuscleOverview()
                
                Section {
                    ActivityWorkoutsPerWeekCell()
                }
                
                Section {
                    ActivitySummaryLast7DaysCell()
                }
                
                ForEach(pinnedChartsStore.pinnedCharts, id: \.self) { chart in
                    if let exercise = self.exerciseStore.find(with: chart.exerciseUuid) {
                        Section {
                            ExerciseChartViewCell(exercise: exercise, measurementType: chart.measurementType)
                        }
                    }
                }
                
                Button(action: {
                    activeSheet = .pinnedChartSelector
                }) {
                    HStack {
                        Image(systemName: "plus")
                        Text("Pin Chart")
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle(Text("My Workouts"))
            .toolbarTitleDisplayMode(.inlineLarge)
            .navigationDestination(item: $selectedWorkout) { workout in
                WorkoutDetailView(workout: workout)
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Edit") { activeSheet = .pinnedChartEditor }
                }
            }
            .sheet(item: $activeSheet) { type in
                sheetView(type: type)
            }
        }
    }
}

private struct PinnedChartEditSheet: View {
    @EnvironmentObject var pinnedChartsStore: PinnedChartsStore
    @EnvironmentObject var exerciseStore: ExerciseStore
    
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationStack {
            List {
                ForEach(pinnedChartsStore.pinnedCharts, id: \.self) { chart in
                    Text((exerciseStore.find(with: chart.exerciseUuid)?.title ?? "Unknown Exercise".localized) + " (\(chart.measurementType.title))")
                }
                .onDelete { offsets in
                    self.pinnedChartsStore.pinnedCharts.remove(atOffsets: offsets)
                }
                .onMove { source, destination in
                    self.pinnedChartsStore.pinnedCharts.move(fromOffsets: source, toOffset: destination)
                }
            }
            .listStyle(.insetGrouped)
            .environment(\.editMode, .constant(.active))
            .overlay {
                if pinnedChartsStore.pinnedCharts.isEmpty {
                    ContentUnavailableView("No Pinned Charts", systemImage: "chart.xyaxis.line", description: Text("You don't have any charts pinned."))
                }
            }
            .navigationTitle("Edit Charts")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) {
                        self.dismiss()
                    }
                }
            }
        }
    }
}

private struct PinnedChartSelectorSheet: View {
    @EnvironmentObject var pinnedChartsStore: PinnedChartsStore
    
    @Environment(\.dismiss) private var dismiss

    let onSelection: (PinnedChart) -> Void
    
    @State private var selectedExercise: Exercise? = nil

    @ObservedObject private var filter: ExerciseGroupFilter
    
    init(exercises: [Exercise], onSelection: @escaping (PinnedChart) -> Void) {
        filter = ExerciseGroupFilter(exerciseGroups: ExerciseStore.splitIntoMuscleGroups(exercises: exercises))
        self.onSelection = onSelection
    }
    
    private func resetAndDismiss() {
        self.dismiss()
        self.filter.filter = ""
    }
    
    private func unpinnedCharts(exercise: Exercise) -> [PinnedChart] {
        WorkoutExerciseChartData.MeasurementType.allCases
            .map { PinnedChart(exerciseUuid: exercise.uuid, measurementType: $0) }
            .filter { !self.pinnedChartsStore.pinnedCharts.contains($0) }
    }
    
    var body: some View {
        NavigationStack {
            ExerciseSingleSelectionView(exerciseGroups: filter.exerciseGroups) { exercise in
                self.selectedExercise = exercise
            }
            .searchable(text: $filter.filter, placement: .navigationBarDrawer(displayMode: .always))
            .navigationTitle("Pin Chart")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) {
                        self.resetAndDismiss()
                    }
                }
            }
            .confirmationDialog(selectedExercise?.title ?? "", isPresented: Binding(isPresenting: $selectedExercise), titleVisibility: .visible, presenting: selectedExercise) { exercise in
                ForEach(unpinnedCharts(exercise: exercise), id: \.self) { pinnedChart in
                    Button(pinnedChart.measurementType.title) {
                        self.onSelection(pinnedChart)
                        self.resetAndDismiss()
                    }
                }
            }
        }
    }
}

#if DEBUG
struct FeedView_Previews : PreviewProvider {
    static var previews: some View {
        Group {
            FeedView()
                .mockEnvironment(weightUnit: .metric)
        }
    }
}
#endif
