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
    static func createPlan(context: NSManagedObjectContext, exercises: [Exercise], goal: Profile.Goal?, avoid: Set<Muscle>, target: Set<Muscle> = [], experience: Profile.Experience? = nil) -> WorkoutPlan {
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
                // one more set for the muscles the user wants to focus on
                let isTarget = exercise.primaryMuscle.first.flatMap({ Exercise.bodyMapMuscle(for: $0) }).map { target.contains($0) } ?? false
                routineExercise.workoutRoutineSets = NSOrderedSet(array: (0..<((isTarget ? 4 : 3) + (experience == .advanced ? 1 : 0))).map { _ -> WorkoutRoutineSet in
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

/// A scrolling ruler with a fixed indicator, like a tape measure.
struct DSRuler: View {
    @Binding var value: Int
    let range: ClosedRange<Int>
    var vertical = false
    /// every n-th tick is longer and labeled
    var major = 10
    var label: (Int) -> String = { "\($0)" }
    
    @State private var position: Int?
    
    private func tick(_ v: Int) -> some View {
        let major = v % self.major == 0
        return Group {
            if vertical {
                HStack(spacing: 14) {
                    DS.faint.frame(width: major ? 60 : 40, height: 1)
                    if major { Text(label(v)).font(.caption).foregroundColor(DS.sub).fixedSize() }
                    Spacer(minLength: 0)
                }
                .frame(height: 10)
            } else {
                VStack(spacing: 6) {
                    Text(major ? label(v) : " ").font(.caption).foregroundColor(DS.sub).fixedSize().frame(width: 10)
                    Spacer(minLength: 0)
                    DS.faint.frame(width: 1, height: major ? 60 : 40)
                }
                .frame(width: 10)
            }
        }
        .id(v)
    }
    
    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: vertical ? .leading : .center) {
                ScrollView(vertical ? .vertical : .horizontal, showsIndicators: false) {
                    if vertical {
                        LazyVStack(spacing: 0) { ForEach(range.reversed(), id: \.self) { tick($0) } }.scrollTargetLayout()
                    } else {
                        LazyHStack(spacing: 0) { ForEach(Array(range), id: \.self) { tick($0) } }.scrollTargetLayout()
                    }
                }
                .contentMargins(vertical ? .vertical : .horizontal, (vertical ? geometry.size.height : geometry.size.width) / 2 - 5, for: .scrollContent)
                .scrollTargetBehavior(.viewAligned)
                .scrollPosition(id: $position, anchor: .center)
                
                if vertical {
                    Capsule().fill(DS.accent).frame(width: 112, height: 2.7)
                } else {
                    Capsule().fill(DS.accent).frame(width: 2.7)
                }
            }
        }
        .onAppear { position = value }
        .onChange(of: value) { if position != value { position = value } }
        .onChange(of: position) { if let position = position, position != value { value = position } }
        .sensoryFeedback(.selection, trigger: value)
    }
}

struct OnboardingView: View {
    @Environment(\.managedObjectContext) var managedObjectContext
    @EnvironmentObject var settingsStore: SettingsStore
    @EnvironmentObject var exerciseStore: ExerciseStore

    let onFinish: () -> Void

    private enum Step: Int, CaseIterable {
        case goal, birthDate, height, weight, targetWeight, summary, targetMuscles, avoid, analysis, plan
    }

    /// A chip of the muscle steps, it stands for one or more muscles of the body map.
    private struct MuscleGroup: Hashable {
        let title: String
        let muscles: [Muscle]
    }

    private static let allMuscles: [Muscle] = [.chest, .upperBack, .lowerBack, .trapezius, .deltoids, .biceps, .triceps, .abs, .obliques, .quadriceps, .hamstring, .gluteal, .calves]
    private static let fullBody = MuscleGroup(title: "Full Body", muscles: [])
    private static let targetGroups = [
        fullBody,
        MuscleGroup(title: "Chest", muscles: [.chest]),
        MuscleGroup(title: "Back", muscles: [.upperBack, .lowerBack, .trapezius]),
        MuscleGroup(title: "Shoulders", muscles: [.deltoids]),
        MuscleGroup(title: "Biceps", muscles: [.biceps]),
        MuscleGroup(title: "Triceps", muscles: [.triceps]),
        MuscleGroup(title: "Abs", muscles: [.abs, .obliques]),
        MuscleGroup(title: "Glutes", muscles: [.gluteal]),
        MuscleGroup(title: "Legs", muscles: [.quadriceps, .hamstring, .calves]),
    ]
    private static let avoidGroups = [
        MuscleGroup(title: "Hip Abductors", muscles: [.gluteal]), // the body map has no abductors
        MuscleGroup(title: "Calves", muscles: [.calves]),
        MuscleGroup(title: "Back", muscles: [.upperBack, .lowerBack, .trapezius]),
        MuscleGroup(title: "Trapezius", muscles: [.trapezius]),
        MuscleGroup(title: "Lower Back", muscles: [.lowerBack]),
        MuscleGroup(title: "Lats", muscles: [.upperBack]),
        MuscleGroup(title: "Triceps", muscles: [.triceps]),
        MuscleGroup(title: "Middle Back", muscles: [.upperBack]),
    ]

    @State private var step = Step.goal
    @State private var goal: Profile.Goal? = ProfileStore.shared.profile.goal
    @State private var sex: Profile.Sex = ProfileStore.shared.profile.sex ?? .male
    @State private var birthDate = ProfileStore.shared.profile.birthDate ?? Calendar.current.date(byAdding: .year, value: -25, to: Date())!
    @State private var height = Int(ProfileStore.shared.profile.height ?? 175)
    @State private var heightInFeet = false
    @State private var weight = SettingsStore.shared.weightUnit == .imperial ? 165 : 75
    @State private var targetWeight = SettingsStore.shared.weightUnit == .imperial ? 165 : 75
    @State private var didChooseTargetWeight = false
    @State private var editingFromSummary = false
    @State private var showBMIInfo = false
    @State private var experience: Profile.Experience = ProfileStore.shared.profile.experience ?? .beginner
    @State private var place: Profile.Place = ProfileStore.shared.profile.place ?? .gym
    @State private var targetSelection = Set<MuscleGroup>()
    @State private var avoidSelection = Set<MuscleGroup>()
    @State private var createdPlan: WorkoutPlan?
    @State private var week = 0

    private var target: Set<Muscle> { Set(targetSelection.flatMap { $0.muscles }) }
    private var avoid: Set<Muscle> { Set(avoidSelection.flatMap { $0.muscles }) }

    private var weightUnit: WeightUnit { settingsStore.weightUnit }
    private var weightUnitTitle: String { MeasurementFormatter().string(from: weightUnit.unit) }

    private var age: Int {
        Calendar.current.dateComponents([.year], from: birthDate, to: Date()).year ?? 0
    }

    private var bmi: Double {
        let kg = WeightUnit.convert(weight: Double(weight), from: weightUnit, to: .metric)
        let m = Double(height) / 100
        return m > 0 ? kg / (m * m) : 0
    }

    private var bmiInfo: (title: String, text: String, color: Color) {
        switch bmi {
        case ..<18.5: return ("Underweight", "A little more food and strength training will help you get to a healthy weight.", DS.orange)
        case ..<25: return ("Normal", "Keep the balance — you are close to your ideal weight.", DS.green)
        case ..<30: return ("Overweight", "Regular workouts and a small calorie deficit will get you there.", DS.orange)
        default: return ("Obese", "Start gently and build the habit — every workout counts.", DS.red)
        }
    }

    /// the goal and the analysis follow the first set of designs: skip button, wide progress, smaller button
    private var isWideStyle: Bool { step == .goal || step == .analysis }

    private func title(_ title: String, _ subtitle: String) -> some View {
        VStack(spacing: 8) {
            Text(title.localized)
                .font(.largeTitle.bold())
                .foregroundColor(DS.ink)
                .multilineTextAlignment(.center)
            Text(subtitle.localized)
                .font(.body)
                .foregroundColor(DS.sub)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 24)
        .padding(.top, 20)
    }

    private func bigValue(_ value: String, _ unit: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(value).font(.system(size: 56, weight: .semibold).monospacedDigit()).foregroundColor(DS.ink)
            Text(unit).font(.title2).foregroundColor(DS.sub)
        }
    }

    private func unitSwitch<Value: Hashable>(_ items: [(Value, String)], _ selection: Binding<Value>) -> some View {
        DSSegmented(items: items.map { ($0.0, $0.1) }, selection: selection)
            .frame(width: 92)
            .padding(.top, 16)
    }

    private func bodyMap(highlight: [Muscle]) -> some View {
        HStack(spacing: 28) {
            ForEach([BodySide.front, .back], id: \.self) { side in
                BodyView(gender: sex == .male ? .male : .female, side: side, style: BodyViewStyle(defaultFillColor: Color(white: 0.42), headColor: Color(white: 0.42), hairColor: Color(white: 0.36)))
                    .highlight(highlight, color: DS.accent)
            }
        }
        .frame(height: 226)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func chips(_ groups: [MuscleGroup], _ selection: Binding<Set<MuscleGroup>>) -> some View {
        FlowLayout(spacing: 10) {
            ForEach(groups, id: \.self) { group in
                let isOn = selection.wrappedValue.contains(group)
                Button {
                    if isOn {
                        selection.wrappedValue.remove(group)
                    } else if group == Self.fullBody {
                        selection.wrappedValue = [group]
                    } else {
                        selection.wrappedValue.remove(Self.fullBody)
                        selection.wrappedValue.insert(group)
                    }
                } label: {
                    Text(group.title.localized)
                        .font(.subheadline)
                        .foregroundColor(isOn ? DS.onAccent : DS.ink)
                        .padding(.horizontal, 12)
                        .frame(height: 34)
                        .background(isOn ? DS.accent : DS.card, in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 24)
    }

    private static let goalEmoji: [Profile.Goal: String] = [.strength: "\u{1F3CB}\u{FE0F}", .muscle: "\u{1F4AA}", .composition: "\u{1F3C3}", .weightLoss: "\u{1F957}"]

    private var heightInches: Binding<Int> {
        Binding(get: { Int((Double(height) / 2.54).rounded()) }, set: { height = Int((Double($0) * 2.54).rounded()) })
    }

    private var weightUnitBinding: Binding<WeightUnit> {
        Binding(get: { weightUnit }, set: { newValue in
            let old = weightUnit
            guard newValue != old else { return }
            weight = min(max(Int(WeightUnit.convert(weight: Double(weight), from: old, to: newValue).rounded()), 30), 300)
            targetWeight = min(max(Int(WeightUnit.convert(weight: Double(targetWeight), from: old, to: newValue).rounded()), 30), 300)
            settingsStore.weightUnit = newValue
        })
    }

    @ViewBuilder
    private var content: some View {
        switch step {
        case .goal:
            title("What's Your Goal?", "Every goal starts with the right plan.")
            VStack(spacing: 12) {
                ForEach(Profile.Goal.allCases, id: \.self) { goal in
                    let isOn = self.goal == goal
                    Button {
                        self.goal = goal
                    } label: {
                        Text((Self.goalEmoji[goal] ?? "") + "  " + goal.title.localized)
                            .font(isOn ? .callout.weight(.semibold) : .callout)
                            .foregroundColor(DS.ink)
                            .frame(maxWidth: .infinity)
                            .frame(height: 80)
                            .background(isOn ? DS.greenTint : DS.card, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(DS.green, lineWidth: isOn ? 1.5 : 0))
                            .overlay(alignment: .topTrailing) {
                                if isOn { Image(systemName: "checkmark.circle.fill").font(.title3).foregroundColor(DS.green).padding(10) }
                            }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 20)
        case .birthDate:
            title("How Old Are You?", "This makes the plan more accurate.")
            Text(Plural.years(age))
                .font(.body)
                .foregroundColor(DS.ink)
                .padding(.horizontal, 20).frame(height: 38)
                .background(DS.chip, in: Capsule())
                .padding(.top, 44)
            DSSegmented(items: Profile.Sex.allCases.map { ($0, $0.title.localized) }, selection: $sex)
                .frame(width: 200)
                .padding(.top, 16)
            DatePicker("Date of Birth", selection: $birthDate, in: ...Date(), displayedComponents: .date)
                .datePickerStyle(.wheel)
                .labelsHidden()
                .padding(.top, 40)
        case .height:
            title("How Tall Are You?", "To calculate your parameters.")
            unitSwitch([(false, "cm".localized), (true, "ft".localized)], $heightInFeet)
            ZStack(alignment: .leading) {
                if heightInFeet {
                    DSRuler(value: heightInches, range: 47...91, vertical: true, major: 12, label: { "\($0 / 12)′" })
                    bigValue("\(heightInches.wrappedValue / 12)′ \(heightInches.wrappedValue % 12)″", "ft".localized)
                        .padding(.leading, 130)
                        .allowsHitTesting(false)
                } else {
                    DSRuler(value: $height, range: 120...230, vertical: true)
                    bigValue("\(height)", MeasurementFormatter().string(from: UnitLength.centimeters))
                        .padding(.leading, 130)
                        .allowsHitTesting(false)
                }
            }
            .frame(height: 440)
            .padding(.top, 8)
        case .weight:
            title("What's Your Current Weight?", "To personalize your plan.")
            unitSwitch([(WeightUnit.metric, "kg".localized), (WeightUnit.imperial, "lb".localized)], weightUnitBinding)
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(String(format: "%.1f", bmi)).font(.title.bold()).foregroundColor(DS.ink)
                    Spacer()
                    Button { self.showBMIInfo = true } label: {
                        DSChip(text: "ⓘ " + "About BMI".localized, font: .footnote)
                    }
                    .buttonStyle(.plain)
                }
                (Text("Your BMI: ".localized) + Text(bmiInfo.title.localized).foregroundColor(bmiInfo.color))
                    .font(.subheadline.weight(.semibold)).foregroundColor(DS.ink)
                Text(bmiInfo.text.localized).font(.subheadline).foregroundColor(DS.ink)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(EdgeInsets(top: 16, leading: 22, bottom: 16, trailing: 20))
            .background(DS.greenTint)
            .overlay(alignment: .leading) { DS.green.frame(width: 3) }
            .padding(.top, 20)
            bigValue("\(weight)", weightUnitTitle).padding(.top, 66)
            DSRuler(value: $weight, range: 30...300).frame(height: 120).padding(.top, 44).id(weightUnit)
        case .targetWeight:
            title("Target Weight", "We'll build the plan so that you reach it.")
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Image(systemName: "checkmark").font(.caption.weight(.semibold)).foregroundColor(DS.green)
                        .padding(.horizontal, 10).frame(height: 26).background(DS.greenTint, in: Capsule())
                    Text("Your Goal").font(.subheadline).foregroundColor(DS.sub)
                    Spacer()
                    Text((targetWeight >= weight ? "+ " : "− ") + "\(abs(targetWeight - weight)) " + weightUnitTitle)
                        .font(.subheadline.weight(.medium)).foregroundColor(DS.onAccent)
                        .padding(.horizontal, 12).frame(height: 26).background(DS.accent, in: Capsule())
                }
                Text((goal?.title.localized ?? "") + " " + (goal.flatMap { Self.goalEmoji[$0] } ?? "")).font(.body).foregroundColor(DS.ink)
            }
            .dsCard(padding: EdgeInsets(top: 12, leading: 16, bottom: 20, trailing: 16), radius: 28)
            .padding(.horizontal, 16)
            .padding(.top, 44)
            bigValue("\(targetWeight)", weightUnitTitle).padding(.top, 44)
            DSRuler(value: $targetWeight, range: 30...300).frame(height: 120).padding(.top, 176)
                .onChange(of: targetWeight) { didChooseTargetWeight = true }
        case .summary:
            title("Your Profile", "Check it and fix it if necessary.")
            DSSection {
                summaryRow("Sex", sex.title.localized, .birthDate)
                summaryRow("Age", Plural.years(age), .birthDate)
                summaryRow("Height", "\(height) " + MeasurementFormatter().string(from: UnitLength.centimeters), .height)
                summaryRow("Current Weight", "\(weight) " + weightUnitTitle, .weight)
                summaryRow("Goal", goal?.title.localized ?? "Not Set".localized, .goal)
                summaryRow("Target Weight", "\(targetWeight) " + weightUnitTitle, .targetWeight)
                Menu {
                    ForEach(Profile.Experience.allCases, id: \.self) { value in
                        Button(value.title.localized) { self.experience = value }
                    }
                } label: {
                    summaryLabel("Training Experience", experience.title.localized)
                }
                .buttonStyle(.plain)
                Menu {
                    ForEach(Profile.Place.allCases, id: \.self) { value in
                        Button(value.title.localized) { self.place = value }
                    }
                } label: {
                    summaryLabel("Training Place", place.title.localized)
                }
                .buttonStyle(.plain)
                summaryRow("Limitations", avoidSelection.isEmpty ? "None".localized : avoidSelection.map { $0.title.localized }.sorted().joined(separator: ", "), .avoid)
            }
            .padding(.horizontal, 16)
            .padding(.top, 24)
        case .targetMuscles:
            title("Target Muscles", "Select the areas")
            bodyMap(highlight: targetSelection.contains(Self.fullBody) ? Self.allMuscles : Array(target)).padding(.top, 76).padding(.bottom, 116)
            chips(Self.targetGroups, $targetSelection)
        case .avoid:
            title("Muscles to Avoid", "Select the muscles to skip — leave it empty to train everything.")
            bodyMap(highlight: Array(avoid)).padding(.top, 52).padding(.bottom, 58)
            chips(Self.avoidGroups, $avoidSelection)
        case .analysis:
            Image(systemName: "checkmark.circle.fill").font(.system(size: 48)).foregroundColor(DS.green).padding(.top, 40)
            title("Analysis Complete", "The data is ready — the plan can be built.").padding(.top, -8).padding(.horizontal, 50)
            DSSection {
                ForEach(Array([("square.stack.3d.up.fill", "Reviewing your goals"), ("text.alignleft", "Checking your activity level"), ("fork.knife", "Optimizing the load"), ("figure.run", "Balancing the muscle groups"), ("arrow.up.right", "Calculating your ideal progress")].enumerated()), id: \.offset) { _, row in
                    HStack(spacing: 12) {
                        Image(systemName: row.0).font(.system(size: 17)).foregroundColor(DS.ink).frame(width: 28)
                        Text(row.1.localized).font(.subheadline.weight(.semibold)).foregroundColor(DS.ink)
                        Spacer(minLength: 0)
                        DSDot(size: 28, background: DS.greenTint) { Image(systemName: "checkmark").font(.caption.weight(.semibold)).foregroundColor(DS.green) }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 24)
        case .plan:
            planContent
        }
    }

    private static let planWeekdays = [("Monday", "Mon"), ("Wednesday", "Wed"), ("Friday", "Fri")]

    private func planTile(_ systemImage: String, _ value: String, _ caption: String) -> some View {
        VStack(spacing: 2) {
            Image(systemName: systemImage).font(.footnote).foregroundColor(DS.sub).padding(.bottom, 2)
            Text(value).font(.subheadline.weight(.semibold)).foregroundColor(DS.ink).lineLimit(1).minimumScaleFactor(0.7)
            Text(caption.localized).font(.caption2).foregroundColor(DS.sub).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(DS.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    /// "40–50 min", from the shortest and the longest routine
    private func durationRange(_ routines: [WorkoutRoutine]) -> String {
        let minutes = routines.map { Int(WorkoutEstimate.duration(sets: $0.numberOfSets) / 60) }
        guard let low = minutes.min(), let high = minutes.max() else { return "—" }
        let roundedLow = low / 5 * 5, roundedHigh = (high + 4) / 5 * 5
        return (roundedLow == roundedHigh ? "\(roundedLow)" : "\(roundedLow)–\(roundedHigh)") + " " + "min".localized
    }

    @ViewBuilder
    private var planContent: some View {
        title("Your Plan Is Ready", "Review your preferences, schedule and workouts.")
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Your Preferences").font(.title2.weight(.semibold)).foregroundColor(DS.ink).padding(.horizontal, 12)
                VStack(alignment: .leading, spacing: 4) {
                    bodyMap(highlight: target.isEmpty ? Self.allMuscles.filter { !avoid.contains($0) } : Array(target))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                    Text("Focus Areas").font(.footnote).foregroundColor(DS.faint)
                    Text(target.isEmpty ? "Full Body".localized : targetSelection.map { $0.title.localized }.sorted().joined(separator: ", ")).font(.body).foregroundColor(DS.ink)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(DS.bg, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            }
            .dsCard(padding: EdgeInsets(top: 16, leading: 4, bottom: 4, trailing: 4), radius: 28)

            if let plan = createdPlan {
                let routines = plan.workoutRoutines?.array as? [WorkoutRoutine] ?? []
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Generated Plan").font(.caption2.weight(.bold)).textCase(.uppercase).foregroundColor(DS.ink)
                        Spacer()
                        Text(Plural.workouts(routines.count)).font(.caption).foregroundColor(DS.sub)
                    }
                    Text(plan.displayTitle).font(.title.bold()).foregroundColor(DS.ink)
                    Text("Monday · Wednesday · Friday").font(.footnote).foregroundColor(DS.sub)
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Weekly Schedule").font(.subheadline.weight(.medium)).foregroundColor(DS.ink)
                        HStack {
                            ForEach(Array(["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"].enumerated()), id: \.offset) { index, day in
                                let isOn = [0, 2, 4].contains(index)
                                Text(day.localized)
                                    .font(isOn ? .caption.weight(.semibold) : .caption)
                                    .foregroundColor(isOn ? DS.ink : DS.faint)
                                    .frame(width: 34, height: 36)
                                    .background(isOn ? DS.accentTint : DS.card, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(isOn ? DS.accent : DS.line))
                                    .frame(maxWidth: .infinity)
                            }
                        }
                        DSDivider().padding(.horizontal, -12)
                        HStack(spacing: 6) {
                            planTile("calendar", String(format: "%lld weeks".localized, 8), "duration")
                            planTile("clock", durationRange(routines), "per workout")
                            planTile(place == .gym ? "dumbbell" : "house", place.shortTitle.localized, "place")
                        }
                    }
                    .padding(12)
                    .background(DS.bg, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(DS.line))

                    DSSegmented(items: (0..<4).map { ($0, String(format: "Week %lld".localized, $0 + 1)) }, selection: $week)
                        .padding(.top, 6)
                    VStack(spacing: 0) {
                        ForEach(Array(zip(Self.planWeekdays, routines).enumerated()), id: \.offset) { index, row in
                            if index > 0 { DSDivider() }
                            HStack {
                                Text(row.0.0.localized).font(.footnote).foregroundColor(DS.sub)
                                Spacer()
                                Text(row.1.displayTitle).font(.footnote.weight(.semibold)).foregroundColor(DS.ink)
                            }
                            .padding(.horizontal, 12)
                            .frame(height: 44)
                        }
                    }
                    .background(DS.bg, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(DS.line))
                    Text("The cycle repeats every week.").font(.caption).foregroundColor(DS.sub).padding(.leading, 2)
                }
                .dsCard(padding: EdgeInsets(top: 16, leading: 14, bottom: 16, trailing: 14), radius: 28)

                Text("Workouts in the Plan").font(.title3.weight(.semibold)).foregroundColor(DS.ink).padding(.top, 12).padding(.leading, 2)
                ForEach(Array(routines.enumerated()), id: \.offset) { index, routine in
                    HStack(spacing: 12) {
                        Text(String(format: "%02d", index + 1))
                            .font(.footnote.weight(.bold).monospacedDigit()).foregroundColor(DS.sub)
                            .frame(width: 35, height: 35)
                            .background(DS.chip, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(routine.displayTitle).font(.subheadline.weight(.semibold)).foregroundColor(DS.ink)
                            Text(Plural.exercises(routine.routineExercises.count) + " · " + Plural.sets(routine.numberOfSets)).font(.caption).foregroundColor(DS.sub)
                        }
                        Spacer()
                        DSChevron()
                    }
                    .dsCard(padding: EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 14), radius: 22)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
    }

    private func summaryLabel(_ title: String, _ value: String) -> some View {
        HStack(spacing: 10) {
            Text(title.localized).font(.callout).foregroundColor(DS.ink)
            Spacer()
            Text(value).font(.callout).foregroundColor(DS.sub).lineLimit(1)
            DSChevron()
        }
        .padding(.horizontal, 16)
        .frame(height: 49.7)
        .contentShape(Rectangle())
    }

    private func summaryRow(_ title: String, _ value: String, _ step: Step) -> some View {
        Button {
            self.editingFromSummary = true
            self.step = step
        } label: {
            summaryLabel(title, value)
        }
        .buttonStyle(.plain)
    }

    private func next() {
        if editingFromSummary, step != .summary {
            // a value was changed from the summary, go straight back to it
            editingFromSummary = false
            if step == .weight, !didChooseTargetWeight { targetWeight = weight }
            step = .summary
            return
        }
        switch step {
        case .weight:
            if !didChooseTargetWeight { targetWeight = weight }
            step = .targetWeight
        case .analysis:
            saveProfile()
            let plan = PlanGenerator.createPlan(context: managedObjectContext, exercises: exerciseStore.shownExercises, goal: goal, avoid: avoid, target: target, experience: experience)
            // Monday, Wednesday, Friday
            for (routine, weekday) in zip(plan.workoutRoutines?.array as? [WorkoutRoutine] ?? [], [2, 4, 6]) { routine.weekdayValues = [weekday] }
            createdPlan = plan
            managedObjectContext.saveOrCrash()
            // the home screen shows the days of this plan
            UserDefaults.standard.set(plan.uuid?.uuidString ?? "", forKey: ProgramSettings.activePlanKey)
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
        profile.experience = experience
        profile.place = place
        let kg = WeightUnit.convert(weight: Double(weight), from: weightUnit, to: .metric)
        profile.targetWeight = WeightUnit.convert(weight: Double(targetWeight), from: weightUnit, to: .metric)
        // going through the onboarding again must not repeat the same entry
        if abs((profile.weights.sorted { $0.date > $1.date }.first?.weight ?? 0) - kg) > 0.05 {
            profile.weights.append(.init(date: Date(), weight: kg))
        }
        ProfileStore.shared.profile = profile
    }

    private var buttonTitle: String {
        switch step {
        case .summary: return "Looks Good, Continue"
        case .plan: return "Get the Plan"
        default: return "Continue"
        }
    }

    private var isButtonEnabled: Bool {
        switch step {
        case .goal: return goal != nil
        case .targetMuscles: return !targetSelection.isEmpty
        default: return true
        }
    }

    private var progress: Double {
        Double(step.rawValue + 1) / Double(Step.allCases.count)
    }

    private func progressBar(width: CGFloat) -> some View {
        ZStack(alignment: .leading) {
            Capsule().fill(DS.chip)
            Capsule().fill(DS.accent).frame(width: width * progress)
        }
        .frame(width: width, height: 4)
    }

    private var topBar: some View {
        ZStack {
            if !isWideStyle {
                progressBar(width: 80)
            }
            HStack(spacing: 8) {
                if step != .goal {
                    DSCircleButton(systemImage: "chevron.left") {
                        self.editingFromSummary = false
                        self.step = Step(rawValue: self.step.rawValue - 1) ?? .goal
                    }
                }
                if isWideStyle {
                    progressBar(width: 134).padding(.leading, step == .goal ? 48 : 0)
                }
                Spacer()
                if isWideStyle {
                    Button { self.onFinish() } label: {
                        Text("Skip").font(.callout).foregroundColor(DS.ink)
                            .padding(.horizontal, 14).frame(height: 44)
                            .background(DS.card, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 52)
        .padding(.top, isWideStyle ? 0 : -5)
    }

    var body: some View {
        VStack(spacing: 0) {
            if step != .plan {
                topBar
            }

            ScrollView {
                VStack(spacing: 0) {
                    content
                }
                .frame(maxWidth: .infinity)
                .padding(.bottom, 24)
            }
            .scrollBounceBehavior(.basedOnSize)
            .dsStatusBarCover()

            Button(action: next) {
                Text(buttonTitle.localized)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundColor(isButtonEnabled ? DS.onAccent : DS.faint)
                    .frame(maxWidth: .infinity)
                    .frame(height: isWideStyle ? 50 : 67)
                    .background(isButtonEnabled ? DS.accent : DS.chip, in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(!isButtonEnabled)
            .padding(.horizontal, isWideStyle ? 24 : 16)
            .padding(.bottom, 8)
        }
        .background(alignment: .top) {
            if step == .analysis {
                LinearGradient(colors: [DS.green.opacity(0.5), .clear], startPoint: .top, endPoint: .bottom).frame(height: 440).ignoresSafeArea()
            }
        }
        .background(DS.bg.ignoresSafeArea())
        .animation(.default, value: step)
        .alert("Body Mass Index", isPresented: $showBMIInfo) {
            Button("OK") {}
        } message: {
            Text("BMI is your weight in kilograms divided by the square of your height in meters. 18.5–25 is considered a normal weight. It does not account for muscle mass.")
        }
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
