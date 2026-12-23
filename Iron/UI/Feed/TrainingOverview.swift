//
//  TrainingOverview.swift
//  Iron
//

import SwiftUI
import CoreData
import MuscleMap
import WorkoutDataKit

/// Progress towards the number of workouts the user wants to do this year.
struct WorkoutGoalCell: View {
    @FetchRequest(fetchRequest: ActivityCalendarView.fetchRequest) var workoutHistory
    
    @AppStorage("yearlyWorkoutGoal") private var goal = 100
    
    @State private var showGoalEditor = false
    
    private var calendar: Calendar { Calendar.current }
    
    private var endOfYear: Date {
        let year = calendar.component(.year, from: Date())
        return calendar.date(from: DateComponents(year: year, month: 12, day: 31)) ?? Date()
    }
    
    private var workoutsThisYear: Int {
        let year = calendar.component(.year, from: Date())
        return workoutHistory.filter { calendar.component(.year, from: $0.safeStart) == year }.count
    }
    
    private var daysLeft: Int {
        max(calendar.dateComponents([.day], from: calendar.startOfDay(for: Date()), to: endOfYear).day ?? 0, 0)
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text("\(workoutsThisYear)")
                    .font(Font.title2.weight(.bold).monospacedDigit())
                Text(String(format: "/%lld workouts".localized, goal))
                    .font(.callout)
                    .foregroundColor(.secondary)
                Spacer()
                Button("Change") {
                    self.showGoalEditor = true
                }
                .font(.footnote)
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .tint(.secondary)
            }
            ProgressView(value: min(Double(workoutsThisYear), Double(max(goal, 1))), total: Double(max(goal, 1)))
            HStack {
                Text(String(format: "Until %@".localized, endOfYear.formatted(.dateTime.day().month(.abbreviated))))
                Spacer()
                Text(String(format: "%lld days left".localized, daysLeft))
            }
            .font(.footnote)
            .foregroundColor(.secondary)
        }
        .padding(.vertical, 4)
        .alert("Workouts This Year", isPresented: $showGoalEditor) {
            TextField("Goal", value: $goal, format: .number)
                .keyboardType(.numberPad)
            Button("Done") {
                self.goal = min(max(self.goal, 1), 999)
            }
        }
    }
}

/// What was trained recently and how recovered the muscles are.
struct MuscleOverview: View {
    @EnvironmentObject var exerciseStore: ExerciseStore
    
    @FetchRequest(fetchRequest: ActivityCalendarView.fetchRequest) var workoutHistory
    
    struct Entry: Identifiable {
        let muscle: Muscle
        let title: String
        var exercises: Int
        var lastTrained: Date
        
        var id: Muscle { muscle }
        
        /// 0 right after the workout, 1 after 72 hours
        var recovery: Double {
            min(max(Date().timeIntervalSince(lastTrained) / (72 * 60 * 60), 0), 1)
        }
    }
    
    /// the muscles trained in the last two weeks
    private var entries: [Entry] {
        let cutoff = Date().addingTimeInterval(-14 * 24 * 60 * 60)
        var order = [Muscle]()
        var entries = [Muscle: Entry]()
        for workout in workoutHistory where workout.safeStart >= cutoff {
            for case let workoutExercise as WorkoutExercise in workout.workoutExercises ?? [] {
                guard let exercise = workoutExercise.exercise(in: exerciseStore.exercises), let name = exercise.primaryMuscle.first, let muscle = Exercise.bodyMapMuscle(for: name) else { continue }
                if var entry = entries[muscle] {
                    entry.exercises += 1
                    entry.lastTrained = max(entry.lastTrained, workout.safeEnd)
                    entries[muscle] = entry
                } else {
                    order.append(muscle)
                    entries[muscle] = Entry(muscle: muscle, title: (Exercise.commonMuscleName(for: name) ?? name).capitalized.localized, exercises: 1, lastTrained: workout.safeEnd)
                }
            }
        }
        return order.compactMap { entries[$0] }
    }
    
    private func tiles(_ entries: [Entry]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 8) {
                ForEach(entries) { entry in
                    VStack(spacing: 2) {
                        MuscleTile(muscle: entry.muscle, size: 78, cornerRadius: 16)
                        Text(entry.title)
                            .font(Font.footnote.weight(.semibold))
                            .lineLimit(1)
                            .padding(.top, 4)
                        Text(String(format: "%lld exercises".localized, entry.exercises))
                            .font(.caption2)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                    .frame(width: 82)
                }
            }
        }
    }
    
    private func recoveryRow(_ entry: Entry) -> some View {
        HStack(spacing: 12) {
            MuscleTile(muscle: entry.muscle, size: 36)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(entry.title)
                        .font(.subheadline)
                    Spacer()
                    Text("\(Int((entry.recovery * 100).rounded()))%")
                        .font(Font.subheadline.monospacedDigit())
                        .foregroundColor(entry.recovery >= 1 ? .green : .secondary)
                }
                ProgressView(value: entry.recovery)
                    .tint(entry.recovery >= 1 ? .green : .accentColor)
            }
        }
    }
    
    var body: some View {
        let entries = self.entries
        if !entries.isEmpty {
            Section(header: Text("Target Muscles"), footer: Text("Muscles trained in the last 14 days.")) {
                tiles(entries)
                    .padding(.vertical, 4)
            }
            Section(header: Text("Muscle Recovery"), footer: Text("An estimate: a muscle counts as recovered 72 hours after it was last trained.")) {
                ForEach(entries.sorted { $0.recovery < $1.recovery }) { entry in
                    recoveryRow(entry)
                }
            }
        }
    }
}
