//
//  WorkoutPreviewView.swift
//  Iron
//

import SwiftUI
import MuscleMap
import WorkoutDataKit

/// The first and last row of a card that is made of several list rows.
struct DSCardCap: View {
    let top: Bool
    var height: CGFloat = 10
    
    var body: some View {
        UnevenRoundedRectangle(topLeadingRadius: top ? DS.cardRadius : 0, bottomLeadingRadius: top ? 0 : DS.cardRadius, bottomTrailingRadius: top ? 0 : DS.cardRadius, topTrailingRadius: top ? DS.cardRadius : 0, style: .continuous)
            .fill(DS.card)
            .frame(height: height)
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 0, leading: DS.screenPadding, bottom: 0, trailing: DS.screenPadding))
    }
}

/// A muscle in a ring that shows a percentage.
struct MuscleRing: View {
    let muscle: Muscle
    let title: String
    let progress: Double
    var color: Color = DS.accent
    
    var body: some View {
        VStack(spacing: 0) {
            MuscleTile(muscle: muscle, size: 66)
                .padding(4)
                .overlay(Circle().stroke(color, lineWidth: 3))
                .overlay(alignment: .bottom) {
                    Text("\(Int((progress * 100).rounded()))%")
                        .font(.caption2.weight(.semibold).monospacedDigit())
                        .foregroundColor(DS.onAccent)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(color, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .offset(y: 6)
                }
            Text(title)
                .font(.footnote)
                .foregroundColor(DS.ink)
                .lineLimit(1)
                .padding(.top, 12)
        }
        .frame(maxWidth: .infinity)
    }
}

/// A warm-up exercise without sets, it is only ticked off.
struct WarmUp: Identifiable, Hashable {
    let id: String
    let title: String
    let systemImage: String
    let muscles: Set<Muscle>
    
    static let minutes = 5
    static var kcal: Int { WorkoutEstimate.kcal(duration: TimeInterval(minutes * 60)) }
    static var caption: String { "\(minutes) " + "min".localized + "  •  \(kcal) " + "kcal".localized }
    
    static let all = [
        WarmUp(id: "legs", title: "Leg Joint Warm-Up", systemImage: "figure.strengthtraining.functional", muscles: [.quadriceps, .hamstring, .gluteal, .calves]),
        WarmUp(id: "shoulders", title: "Shoulder Warm-Up", systemImage: "figure.arms.open", muscles: [.deltoids, .trapezius]),
        WarmUp(id: "upper", title: "Upper Body Warm-Up", systemImage: "figure.flexibility", muscles: [.chest, .upperBack, .biceps, .triceps]),
        WarmUp(id: "core", title: "Core Warm-Up", systemImage: "figure.core.training", muscles: [.abs, .obliques, .lowerBack]),
        WarmUp(id: "cardio", title: "Light Cardio", systemImage: "figure.run", muscles: []),
        WarmUp(id: "wrists", title: "Wrist and Elbow Warm-Up", systemImage: "hand.raised", muscles: []),
    ]
}

/// The warm-up exercises of the routines and which of them are done in a workout. Kept in the user defaults.
final class WarmUpStore: ObservableObject {
    static let shared = WarmUpStore()
    
    private let defaults = UserDefaults.standard
    
    private func key(_ routine: WorkoutRoutine) -> String { "warmUps." + (routine.uuid?.uuidString ?? "") }
    
    /// the chosen warm-ups, or the ones that fit the muscles of the routine
    func warmUps(for routine: WorkoutRoutine, exercises: [Exercise]) -> [WarmUp] {
        if let ids = defaults.stringArray(forKey: key(routine)) {
            return ids.compactMap { id in WarmUp.all.first { $0.id == id } }
        }
        let muscles = Set(routine.muscles(in: exercises).map { $0.muscle })
        let fitting = WarmUp.all.filter { !$0.muscles.isDisjoint(with: muscles) }
        return Array((fitting.isEmpty ? Array(WarmUp.all.prefix(3)) : fitting).prefix(3))
    }
    
    func set(_ warmUps: [WarmUp], for routine: WorkoutRoutine) {
        objectWillChange.send()
        defaults.set(warmUps.map { $0.id }, forKey: key(routine))
    }
    
    private func doneKey(_ workout: Workout) -> String { "warmUpsDone." + (workout.uuid?.uuidString ?? "") }
    
    func done(in workout: Workout) -> Set<String> {
        Set(defaults.stringArray(forKey: doneKey(workout)) ?? [])
    }
    
    func toggle(_ warmUp: WarmUp, in workout: Workout) {
        objectWillChange.send()
        var done = self.done(in: workout)
        if done.contains(warmUp.id) { done.remove(warmUp.id) } else { done.insert(warmUp.id) }
        defaults.set(Array(done), forKey: doneKey(workout))
    }
}

struct WarmUpThumbnail: View {
    let warmUp: WarmUp
    var size: CGFloat = 40
    
    var body: some View {
        Image(systemName: warmUp.systemImage)
            .font(.system(size: size * 0.5))
            .foregroundColor(DS.onAccent)
            .frame(width: size, height: size)
            .background(Color.white, in: RoundedRectangle(cornerRadius: size / 4, style: .continuous))
    }
}

/// The warm-up switch of a routine with the list of the warm-up exercises.
struct WarmUpCard: View {
    @Environment(\.managedObjectContext) var managedObjectContext
    @EnvironmentObject var exerciseStore: ExerciseStore
    @ObservedObject private var store = WarmUpStore.shared
    
    @ObservedObject var workoutRoutine: WorkoutRoutine
    var editable = false
    
    var body: some View {
        let warmUps = store.warmUps(for: workoutRoutine, exercises: exerciseStore.exercises)
        VStack(alignment: .leading, spacing: 16) {
            Toggle(isOn: Binding(get: { workoutRoutine.includesWarmUp }, set: {
                workoutRoutine.includesWarmUp = $0
                managedObjectContext.saveOrCrash()
            })) {
                Text("Warm-Up").font(.title3.weight(.semibold)).foregroundColor(DS.ink)
            }
            if workoutRoutine.includesWarmUp {
                ForEach(warmUps) { warmUp in
                    HStack(spacing: 12) {
                        WarmUpThumbnail(warmUp: warmUp, size: 48)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(warmUp.title.localized).font(.headline).foregroundColor(DS.ink).lineLimit(1)
                            Text(WarmUp.caption).font(.caption).foregroundColor(DS.sub)
                        }
                        Spacer(minLength: 0)
                        Menu {
                            Button("Delete", systemImage: "trash", role: .destructive) {
                                store.set(warmUps.filter { $0 != warmUp }, for: workoutRoutine)
                            }
                        } label: {
                            DSDot { Image(systemName: "ellipsis").font(.footnote).foregroundColor(DS.sub) }
                        }
                    }
                }
                let remaining = WarmUp.all.filter { !warmUps.contains($0) }
                if editable, !remaining.isEmpty {
                    DSDivider()
                    Menu {
                        ForEach(remaining) { warmUp in
                            Button(warmUp.title.localized) { store.set(warmUps + [warmUp], for: workoutRoutine) }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "plus").font(.footnote.weight(.semibold))
                            Text("Add a Warm-Up Exercise").font(.subheadline)
                        }
                        .foregroundColor(DS.ink)
                        .frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .dsCard(padding: EdgeInsets(top: 14, leading: 14, bottom: 14, trailing: 14))
    }
}

/// What a routine consists of, shown before the workout is started.
struct WorkoutPreviewView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.managedObjectContext) var managedObjectContext
    @EnvironmentObject var exerciseStore: ExerciseStore
    @EnvironmentObject var settingsStore: SettingsStore
    
    @ObservedObject var workoutRoutine: WorkoutRoutine
    let onStart: () -> Void
    
    @FetchRequest(fetchRequest: ActivityCalendarView.fetchRequest) var workoutHistory
    
    @State private var showEditor = false
    
    /// how recovered the muscle is, 1 after 72 hours
    private func recovery(of muscle: Muscle) -> Double {
        for workout in workoutHistory.prefix(20) {
            for case let workoutExercise as WorkoutExercise in workout.workoutExercises ?? [] {
                if workoutExercise.exercise(in: exerciseStore.exercises)?.primaryMuscle.first.flatMap({ Exercise.bodyMapMuscle(for: $0) }) == muscle {
                    return min(max(Date().timeIntervalSince(workout.safeEnd) / (72 * 60 * 60), 0), 1)
                }
            }
        }
        return 1
    }
    
    private func subtitle(_ routineExercise: WorkoutRoutineExercise) -> String {
        let sets = routineExercise.workoutRoutineSets?.array as? [WorkoutRoutineSet] ?? []
        var parts = [Plural.setsShort(sets.count)]
        if let first = sets.first, let reps = WorkoutRoutineSetCell.repetitionIntervalString(minRepetitions: first.minRepetitions?.intValue, maxRepetitions: first.maxRepetitions?.intValue) {
            parts.append(reps + " " + ((routineExercise.exercise(in: exerciseStore.exercises)?.isTimeBased ?? false) ? "sec" : "reps").localized)
        }
        if let weight = sets.compactMap({ $0.weightValue }).max(), weight > 0 {
            parts.append(WeightUnit.format(weight: weight, from: .metric, to: settingsStore.weightUnit))
        }
        return parts.joined(separator: "  •  ")
    }
    
    private var estimatedDuration: TimeInterval {
        WorkoutEstimate.duration(sets: workoutRoutine.numberOfSets + (workoutRoutine.includesWarmUp ? workoutRoutine.routineExercises.count : 0))
    }
    
    private var volume: Double {
        workoutRoutine.routineExercises.reduce(0) { total, routineExercise in
            total + (routineExercise.workoutRoutineSets?.array as? [WorkoutRoutineSet] ?? []).reduce(0) { $0 + ($1.weightValue ?? 0) * Double($1.minRepetitionsValue ?? 0) }
        }
    }
    
    var body: some View {
        let muscles = workoutRoutine.muscles(in: exerciseStore.exercises)
        VStack(spacing: 0) {
            DSNavBar(title: workoutRoutine.displayTitle) {
                DSCircleButton(systemImage: "xmark") { self.dismiss() }
            } trailing: {
                Menu {
                    Button("Edit", systemImage: "pencil") { self.showEditor = true }
                } label: {
                    DSCircleLabel(systemImage: "ellipsis")
                }
            }
            
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    DSStats(items: [
                        ("Calories", "\(WorkoutEstimate.kcal(duration: estimatedDuration))"),
                        ("Time", WorkoutEstimate.durationString(estimatedDuration)),
                        ("Volume", volume > 0 ? WeightUnit.format(weight: volume, from: .metric, to: settingsStore.weightUnit) : "—"),
                    ])
                    .padding(.horizontal, -8)
                    
                    if !muscles.isEmpty {
                        Text("Target Muscles")
                            .font(.headline)
                            .foregroundColor(DS.ink)
                            .padding(.top, 12)
                        HStack(alignment: .top, spacing: 0) {
                            ForEach(muscles.prefix(4), id: \.muscle) { entry in
                                let value = recovery(of: entry.muscle)
                                MuscleRing(muscle: entry.muscle, title: entry.title, progress: value, color: value >= 0.9 ? DS.green : value >= 0.5 ? DS.orange : DS.red)
                            }
                        }
                        .padding(.top, 12)
                        .padding(.bottom, 16)
                    }
                    
                    WarmUpCard(workoutRoutine: workoutRoutine)
                    
                    Text(Plural.exercises(workoutRoutine.routineExercises.count))
                        .font(.headline)
                        .foregroundColor(DS.ink)
                        .padding(.top, 20)
                        .padding(.bottom, 8)
                    
                    VStack(spacing: 8) {
                        ForEach(workoutRoutine.routineExercises) { routineExercise in
                            DSExerciseRow(exercise: routineExercise.exercise(in: exerciseStore.exercises), subtitle: subtitle(routineExercise)) {
                                Button { self.showEditor = true } label: {
                                    DSDot { Image(systemName: "ellipsis").font(.footnote).foregroundColor(DS.sub) }
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(Text("Edit"))
                            }
                            .dsCard(padding: EdgeInsets(top: 10, leading: 14, bottom: 10, trailing: 14))
                        }
                    }
                }
                .padding(.horizontal, DS.screenPadding)
                .padding(.bottom, 90)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            DSPrimaryButton(title: "Start Workout".localized, systemImage: "play.fill", action: onStart)
                .padding(.horizontal, 24)
                .padding(.bottom, 8)
        }
        .dsAttribution()
        .dsScreen()
        .toolbar(.hidden, for: .tabBar)
        .sheet(isPresented: $showEditor) {
            NavigationStack {
                WorkoutRoutineView(workoutRoutine: workoutRoutine)
            }
            .environmentObject(exerciseStore)
            .environmentObject(settingsStore)
            .environment(\.managedObjectContext, managedObjectContext)
        }
    }
}
