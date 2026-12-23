//
//  ExerciseMuscleMapView.swift
//  Iron
//

import SwiftUI
import MuscleMap
import WorkoutDataKit

extension Exercise {
    /// Maps the muscle names of the exercises to the muscles of the body map.
    static func bodyMapMuscle(for muscle: String) -> Muscle? {
        switch muscle {
        case "abdominals": return .abs
        case "biceps brachii": return .biceps
        case "deltoid": return .deltoids
        case "erector spinae": return .lowerBack
        case "gastrocnemius", "soleus": return .calves
        case "glutaeus maximus": return .gluteal
        case "ischiocrural muscles": return .hamstring
        case "latissimus dorsi": return .upperBack
        case "obliques": return .obliques
        case "pectoralis major": return .chest
        case "quadriceps": return .quadriceps
        case "trapezius": return .trapezius
        case "triceps brachii": return .triceps
        default: return nil
        }
    }
}

/// Front and back view of the body with the primary and secondary muscles highlighted.
struct ExerciseMuscleMapView: View {
    let primaryMuscles: [Muscle]
    let secondaryMuscles: [Muscle]
    
    init(primaryMuscles: [String], secondaryMuscles: [String]) {
        let primary = primaryMuscles.compactMap { Exercise.bodyMapMuscle(for: $0) }
        self.primaryMuscles = primary
        self.secondaryMuscles = secondaryMuscles.compactMap { Exercise.bodyMapMuscle(for: $0) }.filter { !primary.contains($0) }
    }
    
    init(exercise: Exercise) {
        self.init(primaryMuscles: exercise.primaryMuscle, secondaryMuscles: exercise.secondaryMuscle)
    }
    
    var isEmpty: Bool {
        primaryMuscles.isEmpty && secondaryMuscles.isEmpty
    }
    
    private static let style = BodyViewStyle(
        defaultFillColor: Color(.systemGray3),
        headColor: Color(.systemGray3),
        hairColor: Color(.systemGray2)
    )
    
    private func bodyView(side: BodySide) -> some View {
        BodyView(gender: .male, side: side, style: Self.style)
            .highlight(secondaryMuscles, color: .accentColor, opacity: 0.4)
            .highlight(primaryMuscles, color: .accentColor)
    }
    
    var body: some View {
        HStack(spacing: 24) {
            bodyView(side: .front)
            bodyView(side: .back)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true) // the muscles are listed as text next to the map
    }
}

/// A close-up of the body with a single muscle highlighted.
struct MuscleTile: View {
    let muscle: Muscle
    var size: CGFloat = 64
    var cornerRadius: CGFloat? = nil // a circle by default
    
    /// which side shows the muscle best and where it is on the body (0 = head, 1 = feet)
    private var placement: (side: BodySide, center: CGFloat) {
        switch muscle {
        case .chest: return (.front, 0.26)
        case .abs: return (.front, 0.36)
        case .obliques: return (.front, 0.37)
        case .biceps: return (.front, 0.30)
        case .deltoids: return (.front, 0.23)
        case .quadriceps: return (.front, 0.66)
        case .triceps: return (.back, 0.30)
        case .trapezius: return (.back, 0.21)
        case .upperBack: return (.back, 0.27)
        case .lowerBack: return (.back, 0.40)
        case .gluteal: return (.back, 0.52)
        case .hamstring: return (.back, 0.66)
        case .calves: return (.back, 0.80)
        default: return (.front, 0.35)
        }
    }
    
    private static let style = BodyViewStyle(
        defaultFillColor: Color(.systemGray2),
        headColor: Color(.systemGray2),
        hairColor: Color(.systemGray)
    )
    
    var body: some View {
        let height = size * 3.4
        BodyView(gender: .male, side: placement.side, style: Self.style)
            .highlight(muscle, color: .accentColor)
            .frame(width: height / 2, height: height)
            .offset(y: height / 2 - height * placement.center)
            .frame(width: size, height: size)
            .background(Color(.tertiarySystemFill))
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius ?? size / 2, style: .continuous))
            .allowsHitTesting(false) // the body view would swallow the taps of the cards it is shown on
            .accessibilityHidden(true)
    }
}

/// The muscles a workout trains with the share of completed sets.
struct TargetMusclesView: View {
    struct Entry: Identifiable {
        let muscle: Muscle
        let title: String
        let completedSets: Int
        let totalSets: Int
        
        var id: Muscle { muscle }
        var progress: Double { totalSets > 0 ? Double(completedSets) / Double(totalSets) : 0 }
    }
    
    let entries: [Entry]
    
    static func entries(for workout: Workout, exercises: [Exercise]) -> [Entry] {
        var order = [Muscle]()
        var sets = [Muscle: (title: String, completed: Int, total: Int)]()
        for case let workoutExercise as WorkoutExercise in workout.workoutExercises ?? [] {
            guard let exercise = workoutExercise.exercise(in: exercises), let name = exercise.primaryMuscle.first, let muscle = Exercise.bodyMapMuscle(for: name) else { continue }
            if sets[muscle] == nil {
                order.append(muscle)
                sets[muscle] = ((Exercise.commonMuscleName(for: name) ?? name).capitalized.localized, 0, 0)
            }
            sets[muscle]!.completed += workoutExercise.numberOfCompletedSets ?? 0
            sets[muscle]!.total += workoutExercise.workoutSets?.count ?? 0
        }
        return order.map { Entry(muscle: $0, title: sets[$0]!.title, completedSets: sets[$0]!.completed, totalSets: sets[$0]!.total) }
    }
    
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 14) {
                ForEach(entries) { entry in
                    VStack(spacing: 4) {
                        MuscleTile(muscle: entry.muscle, size: 62)
                            .padding(4)
                            .overlay(Circle().stroke(Color(.tertiarySystemFill), lineWidth: 3))
                            .overlay(
                                Circle()
                                    .trim(from: 0, to: entry.progress)
                                    .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                                    .rotationEffect(.degrees(-90))
                            )
                            .overlay(alignment: .bottom) {
                                Text("\(Int((entry.progress * 100).rounded()))%")
                                    .font(Font.caption2.weight(.semibold).monospacedDigit())
                                    .foregroundColor(.black)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 1)
                                    .background(Color.accentColor, in: Capsule())
                                    .offset(y: 6)
                            }
                        Text(entry.title)
                            .font(.footnote)
                            .lineLimit(1)
                            .padding(.top, 6)
                    }
                    .frame(width: 76)
                }
            }
            .padding(.horizontal, 2)
            .padding(.vertical, 4)
        }
    }
}

#if DEBUG
struct ExerciseMuscleMapView_Previews: PreviewProvider {
    static var previews: some View {
        ExerciseMuscleMapView(primaryMuscles: ["pectoralis major"], secondaryMuscles: ["deltoid", "triceps brachii"])
            .frame(height: 240)
            .padding()
    }
}
#endif
