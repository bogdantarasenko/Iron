//
//  OnboardingView.swift
//  Iron
//

import SwiftUI
import CoreData
import MuscleMap
import WorkoutDataKit

/// Builds a simple full body plan from the built in exercises.
enum PlanGenerator {
    /// everkinetic ids, one exercise per muscle group
    private static let routines: [[Int]] = [
        [122, 42, 298, 9001, 224, 291], // squat, bench press, row, overhead press, curl, crunch
        [99, 31, 95, 18, 205, 21], // deadlift, incline bench press, pulldown, lateral raise, pushdown, leg raises
        [127, 55, 25, 12, 227, 108], // leg press, dumbbell bench press, seated row, shoulder press, hammer curl, plank
    ]
    
    static func repetitions(for goal: Profile.Goal?) -> (min: Int16, max: Int16) {
        switch goal {
        case .strength: return (4, 6)
        case .muscle: return (8, 12)
        default: return (10, 15)
        }
    }
    
    /// - Parameter avoid: muscles (body map) that should not be the primary muscle of an exercise
    @discardableResult
    static func createPlan(context: NSManagedObjectContext, exercises: [Exercise], goal: Profile.Goal?, avoid: Set<Muscle>) -> WorkoutPlan {
        let plan = WorkoutPlan.create(context: context)
        plan.title = "My Plan".localized
        let reps = repetitions(for: goal)
        let letters = ["A", "B", "C"]
        var workoutRoutines = [WorkoutRoutine]()
        for (index, ids) in routines.enumerated() {
            let routineExercises: [WorkoutRoutineExercise] = ids.compactMap { id in
                guard let exercise = exercises.first(where: { $0.everkineticId == id }) else { return nil }
                if let muscle = exercise.primaryMuscle.first.flatMap({ Exercise.bodyMapMuscle(for: $0) }), avoid.contains(muscle) { return nil }
                let routineExercise = WorkoutRoutineExercise.create(context: context)
                routineExercise.exerciseUuid = exercise.uuid
                routineExercise.workoutRoutineSets = NSOrderedSet(array: (0..<3).map { _ -> WorkoutRoutineSet in
                    let set = WorkoutRoutineSet.create(context: context)
                    if exercise.isTimeBased {
                        set.minRepetitionsValue = 30
                        set.maxRepetitionsValue = 60
                    } else {
                        set.minRepetitionsValue = reps.min
                        set.maxRepetitionsValue = reps.max
                    }
                    return set
                })
                return routineExercise
            }
            guard !routineExercises.isEmpty else { continue }
            let routine = WorkoutRoutine.create(context: context)
            routine.title = String(format: "Full Body · %@".localized, letters[index])
            routine.workoutRoutineExercises = NSOrderedSet(array: routineExercises)
            workoutRoutines.append(routine)
        }
        plan.workoutRoutines = NSOrderedSet(array: workoutRoutines)
        return plan
    }
}

struct OnboardingView: View {
    @Environment(\.managedObjectContext) var managedObjectContext
    @EnvironmentObject var settingsStore: SettingsStore
    @EnvironmentObject var exerciseStore: ExerciseStore
    
    let onFinish: () -> Void
    
    private enum Step: Int, CaseIterable {
        case goal, birthDate, height, weight, targetWeight, avoid, summary, plan
    }
    
    @State private var step = Step.goal
    @State private var goal: Profile.Goal? = ProfileStore.shared.profile.goal
    @State private var sex: Profile.Sex = ProfileStore.shared.profile.sex ?? .male
    @State private var birthDate = ProfileStore.shared.profile.birthDate ?? Calendar.current.date(byAdding: .year, value: -25, to: Date())!
    @State private var height = Int(ProfileStore.shared.profile.height ?? 175)
    @State private var weight = 75
    @State private var targetWeight = 75
    @State private var avoid = Set<Muscle>()
    @State private var createdPlan: WorkoutPlan?
    
    private static let selectableMuscles: [Muscle] = [.chest, .upperBack, .lowerBack, .trapezius, .deltoids, .biceps, .triceps, .abs, .quadriceps, .hamstring, .gluteal, .calves]
    
    private var weightUnit: WeightUnit { settingsStore.weightUnit }
    
    private var age: Int {
        Calendar.current.dateComponents([.year], from: birthDate, to: Date()).year ?? 0
    }
    
    private var bmi: Double {
        let kg = WeightUnit.convert(weight: Double(weight), from: weightUnit, to: .metric)
        let m = Double(height) / 100
        return m > 0 ? kg / (m * m) : 0
    }
    
    private var bmiTitle: String {
        switch bmi {
        case ..<18.5: return "Underweight"
        case ..<25: return "Normal"
        case ..<30: return "Overweight"
        default: return "Obese"
        }
    }
    
    private func title(_ title: String, _ subtitle: String) -> some View {
        VStack(spacing: 8) {
            Text(title.localized)
                .font(.largeTitle.bold())
                .multilineTextAlignment(.center)
            Text(subtitle.localized)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 24)
        .padding(.top, 12)
    }
    
    private func bigValue(_ value: String, _ unit: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(value).font(.system(size: 56, weight: .semibold).monospacedDigit())
            Text(unit).font(.title2).foregroundColor(.secondary)
        }
    }
    
    private func muscleName(_ muscle: Muscle) -> String {
        muscle.displayName
    }
    
    private func bodyMap(highlight: [Muscle]) -> some View {
        HStack(spacing: 24) {
            ForEach([BodySide.front, .back], id: \.self) { side in
                BodyView(gender: sex == .male ? .male : .female, side: side, style: BodyViewStyle(defaultFillColor: Color(.systemGray2), headColor: Color(.systemGray2), hairColor: Color(.systemGray)))
                    .highlight(highlight, color: .accentColor)
            }
        }
        .frame(height: 230)
    }
    
    @ViewBuilder
    private var content: some View {
        switch step {
        case .goal:
            title("What's Your Goal?", "Every goal starts with the right plan.")
            VStack(spacing: 12) {
                ForEach(Profile.Goal.allCases, id: \.self) { goal in
                    Button {
                        self.goal = goal
                    } label: {
                        Text(goal.title.localized)
                            .font(self.goal == goal ? .callout.weight(.semibold) : .callout)
                            .foregroundColor(.primary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 26)
                            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Color.accentColor, lineWidth: self.goal == goal ? 1.5 : 0))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 20)
        case .birthDate:
            title("How Old Are You?", "This makes the plan more accurate.")
            Text(String(format: "%lld years".localized, age))
                .padding(.horizontal, 16).padding(.vertical, 8)
                .background(Color(.secondarySystemGroupedBackground), in: Capsule())
                .padding(.top, 24)
            Picker("Sex", selection: $sex) {
                ForEach(Profile.Sex.allCases, id: \.self) { Text($0.title.localized).tag($0) }
            }
            .pickerStyle(.segmented)
            .frame(width: 220)
            .padding(.top, 12)
            DatePicker("Date of Birth", selection: $birthDate, in: ...Date(), displayedComponents: .date)
                .datePickerStyle(.wheel)
                .labelsHidden()
        case .height:
            title("How Tall Are You?", "To calculate your parameters.")
            Spacer()
            bigValue("\(height)", MeasurementFormatter().string(from: UnitLength.centimeters))
            Picker("Height", selection: $height) {
                ForEach(120...230, id: \.self) { Text("\($0)").tag($0) }
            }
            .pickerStyle(.wheel)
        case .weight:
            title("What's Your Current Weight?", "To personalize your plan.")
            VStack(alignment: .leading, spacing: 6) {
                Text(String(format: "%.1f", bmi)).font(.title.bold())
                Text(String(format: "Your BMI: %@".localized, bmiTitle.localized)).font(.subheadline.weight(.semibold))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(Color.green.opacity(0.18))
            .overlay(alignment: .leading) { Color.green.frame(width: 3) }
            .padding(.top, 20)
            Spacer()
            bigValue("\(weight)", MeasurementFormatter().string(from: weightUnit.unit))
            Picker("Weight", selection: $weight) {
                ForEach(30...300, id: \.self) { Text("\($0)").tag($0) }
            }
            .pickerStyle(.wheel)
        case .targetWeight:
            title("Target Weight", "We'll build the plan so that you reach it.")
            HStack {
                Text(goal?.title.localized ?? "")
                Spacer()
                Text(String(format: "%+lld", targetWeight - weight) + " " + MeasurementFormatter().string(from: weightUnit.unit))
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.black)
                    .padding(.horizontal, 12).padding(.vertical, 5)
                    .background(Color.accentColor, in: Capsule())
            }
            .padding(16)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .padding(.horizontal, 16)
            .padding(.top, 20)
            Spacer()
            bigValue("\(targetWeight)", MeasurementFormatter().string(from: weightUnit.unit))
            Picker("Target Weight", selection: $targetWeight) {
                ForEach(30...300, id: \.self) { Text("\($0)").tag($0) }
            }
            .pickerStyle(.wheel)
        case .avoid:
            title("Muscles to Avoid", "Select the muscles to skip — leave it empty to train everything.")
            bodyMap(highlight: Array(avoid))
                .padding(.top, 8)
            FlowLayout(spacing: 10) {
                ForEach(Self.selectableMuscles, id: \.self) { muscle in
                    let isOn = avoid.contains(muscle)
                    Button {
                        if isOn { self.avoid.remove(muscle) } else { self.avoid.insert(muscle) }
                    } label: {
                        Text(muscleName(muscle))
                            .font(.subheadline)
                            .foregroundColor(isOn ? .black : .primary)
                            .padding(.horizontal, 14).padding(.vertical, 8)
                            .background(isOn ? Color.accentColor : Color(.secondarySystemGroupedBackground), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
        case .summary:
            title("Your Profile", "Check it and fix it if necessary.")
            VStack(spacing: 0) {
                summaryRow("Sex", sex.title.localized, .birthDate)
                Divider().padding(.leading, 16)
                summaryRow("Age", String(format: "%lld years".localized, age), .birthDate)
                Divider().padding(.leading, 16)
                summaryRow("Height", "\(height) " + MeasurementFormatter().string(from: UnitLength.centimeters), .height)
                Divider().padding(.leading, 16)
                summaryRow("Current Weight", "\(weight) " + MeasurementFormatter().string(from: weightUnit.unit), .weight)
                Divider().padding(.leading, 16)
                summaryRow("Goal", goal?.title.localized ?? "Not Set".localized, .goal)
                Divider().padding(.leading, 16)
                summaryRow("Target Weight", "\(targetWeight) " + MeasurementFormatter().string(from: weightUnit.unit), .targetWeight)
                Divider().padding(.leading, 16)
                summaryRow("Muscles to Avoid", avoid.isEmpty ? "None".localized : avoid.map { muscleName($0) }.sorted().joined(separator: ", "), .avoid)
            }
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .padding(.horizontal, 16)
            .padding(.top, 20)
        case .plan:
            title("Your Plan Is Ready", "Review your schedule and workouts.")
            bodyMap(highlight: Self.selectableMuscles.filter { !avoid.contains($0) })
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity)
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                .padding(.horizontal, 16)
                .padding(.top, 16)
            if let plan = createdPlan {
                VStack(spacing: 8) {
                    ForEach(Array((plan.workoutRoutines?.array as? [WorkoutRoutine] ?? []).enumerated()), id: \.offset) { index, routine in
                        HStack(spacing: 12) {
                            Text(String(format: "%02d", index + 1))
                                .font(.footnote.weight(.bold).monospacedDigit())
                                .foregroundColor(.secondary)
                                .frame(width: 36, height: 36)
                                .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            VStack(alignment: .leading, spacing: 1) {
                                Text(routine.displayTitle).font(.headline)
                                Text(String(format: "%lld exercises".localized, routine.workoutRoutineExercises?.count ?? 0))
                                    .font(.footnote).foregroundColor(.secondary)
                            }
                            Spacer()
                        }
                        .padding(12)
                        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
            }
        }
    }
    
    private func summaryRow(_ title: String, _ value: String, _ step: Step) -> some View {
        Button {
            self.step = step
        } label: {
            HStack {
                Text(title.localized).foregroundColor(.primary)
                Spacer()
                Text(value).foregroundColor(.secondary).lineLimit(1)
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundColor(Color(.tertiaryLabel))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
    
    private func next() {
        switch step {
        case .weight:
            if ProfileStore.shared.profile.targetWeight == nil { targetWeight = weight }
            step = .targetWeight
        case .summary:
            saveProfile()
            createdPlan = PlanGenerator.createPlan(context: managedObjectContext, exercises: exerciseStore.shownExercises, goal: goal, avoid: avoid)
            managedObjectContext.saveOrCrash()
            step = .plan
        case .plan:
            onFinish()
        default:
            step = Step(rawValue: step.rawValue + 1) ?? .plan
        }
    }
    
    private func saveProfile() {
        var profile = ProfileStore.shared.profile
        profile.goal = goal
        profile.sex = sex
        profile.birthDate = birthDate
        profile.height = Double(height)
        let kg = WeightUnit.convert(weight: Double(weight), from: weightUnit, to: .metric)
        profile.targetWeight = WeightUnit.convert(weight: Double(targetWeight), from: weightUnit, to: .metric)
        profile.weights.append(.init(date: Date(), weight: kg))
        ProfileStore.shared.profile = profile
    }
    
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                if step != .goal && step != .plan {
                    Button("Back (navigation)", systemImage: "chevron.left") {
                        self.step = Step(rawValue: self.step.rawValue - 1) ?? .goal
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                } else {
                    Color.clear.frame(width: 44, height: 44)
                }
                ProgressView(value: Double(step.rawValue + 1), total: Double(Step.allCases.count))
                    .frame(maxWidth: 110)
                    .frame(maxWidth: .infinity)
                if step != .plan {
                    Button("Skip") { self.onFinish() }
                        .buttonStyle(.glass)
                } else {
                    Color.clear.frame(width: 44, height: 44)
                }
            }
            .padding(.horizontal, 16)
            .frame(height: 52)
            
            ScrollView {
                VStack(spacing: 0) {
                    content
                }
                .frame(maxWidth: .infinity)
                .padding(.bottom, 24)
            }
            .scrollBounceBehavior(.basedOnSize)
            
            Button(action: next) {
                Text((step == .summary ? "Looks Good, Continue" : step == .plan ? "Get the Plan" : "Continue").localized)
                    .font(.headline)
                    .foregroundStyle(.black) // the accent color is white
                    .frame(maxWidth: .infinity)
                    .padding(8)
            }
            .buttonStyle(.glassProminent)
            .disabled(step == .goal && goal == nil)
            .padding(.horizontal, 24)
            .padding(.bottom, 12)
        }
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
        .animation(.default, value: step)
    }
}

/// Lays out its subviews in centered rows.
private struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    
    private func rows(_ subviews: Subviews, width: CGFloat) -> [[(index: Int, size: CGSize)]] {
        var rows = [[(index: Int, size: CGSize)]](); var current = [(index: Int, size: CGSize)](); var x: CGFloat = 0
        for (index, subview) in subviews.enumerated() {
            let size = subview.sizeThatFits(.unspecified)
            if !current.isEmpty && x + size.width > width { rows.append(current); current = []; x = 0 }
            current.append((index, size)); x += size.width + spacing
        }
        if !current.isEmpty { rows.append(current) }
        return rows
    }
    
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 320
        let rows = self.rows(subviews, width: width)
        let height = rows.reduce(0) { $0 + ($1.map { $0.size.height }.max() ?? 0) } + CGFloat(max(rows.count - 1, 0)) * spacing
        return CGSize(width: width, height: height)
    }
    
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(subviews, width: bounds.width) {
            let rowWidth = row.reduce(0) { $0 + $1.size.width } + CGFloat(row.count - 1) * spacing
            var x = bounds.minX + (bounds.width - rowWidth) / 2
            let rowHeight = row.map { $0.size.height }.max() ?? 0
            for item in row {
                subviews[item.index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(item.size))
                x += item.size.width + spacing
            }
            y += rowHeight + spacing
        }
    }
}
