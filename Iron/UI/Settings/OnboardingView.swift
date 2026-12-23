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
    static func createPlan(context: NSManagedObjectContext, exercises: [Exercise], goal: Profile.Goal?, avoid: Set<Muscle>, target: Set<Muscle> = []) -> WorkoutPlan {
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
                routineExercise.workoutRoutineSets = NSOrderedSet(array: (0..<(isTarget ? 4 : 3)).map { _ -> WorkoutRoutineSet in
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
    
    @State private var position: Int?
    
    private func tick(_ v: Int) -> some View {
        let major = v % 10 == 0
        return Group {
            if vertical {
                HStack(spacing: 14) {
                    DS.faint.frame(width: major ? 60 : 40, height: 1)
                    if major { Text("\(v)").font(.caption).foregroundColor(DS.sub).fixedSize() }
                    Spacer(minLength: 0)
                }
                .frame(height: 10)
            } else {
                VStack(spacing: 6) {
                    Text(major ? "\(v)" : " ").font(.caption).foregroundColor(DS.sub).fixedSize().frame(width: 10)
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
        case goal, birthDate, height, weight, targetWeight, targetMuscles, avoid, summary, analysis, plan
    }
    
    @State private var step = Step.goal
    @State private var goal: Profile.Goal? = ProfileStore.shared.profile.goal
    @State private var sex: Profile.Sex = ProfileStore.shared.profile.sex ?? .male
    @State private var birthDate = ProfileStore.shared.profile.birthDate ?? Calendar.current.date(byAdding: .year, value: -25, to: Date())!
    @State private var height = Int(ProfileStore.shared.profile.height ?? 175)
    @State private var weight = SettingsStore.shared.weightUnit == .imperial ? 165 : 75
    @State private var targetWeight = SettingsStore.shared.weightUnit == .imperial ? 165 : 75
    @State private var didChooseTargetWeight = false
    @State private var editingFromSummary = false
    @State private var showBMIInfo = false
    @State private var target = Set<Muscle>()
    @State private var avoid = Set<Muscle>()
    @State private var createdPlan: WorkoutPlan?
    
    private static let selectableMuscles: [Muscle] = [.chest, .upperBack, .lowerBack, .trapezius, .deltoids, .biceps, .triceps, .abs, .quadriceps, .hamstring, .gluteal, .calves]
    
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
    
    private func chips(_ selection: Binding<Set<Muscle>>) -> some View {
        FlowLayout(spacing: 10) {
            ForEach(Self.selectableMuscles, id: \.self) { muscle in
                let isOn = selection.wrappedValue.contains(muscle)
                Button {
                    if isOn { selection.wrappedValue.remove(muscle) } else { selection.wrappedValue.insert(muscle) }
                } label: {
                    Text(muscle.displayName)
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
            ZStack(alignment: .leading) {
                DSRuler(value: $height, range: 120...230, vertical: true)
                bigValue("\(height)", MeasurementFormatter().string(from: UnitLength.centimeters))
                    .padding(.leading, 130)
                    .allowsHitTesting(false)
            }
            .frame(height: 480)
            .padding(.top, 24)
        case .weight:
            title("What's Your Current Weight?", "To personalize your plan.")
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
            bigValue("\(weight)", weightUnitTitle).padding(.top, 36)
            DSRuler(value: $weight, range: 30...300).frame(height: 120).padding(.top, 20)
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
            DSRuler(value: $targetWeight, range: 30...300).frame(height: 120).padding(.top, 110)
                .onChange(of: targetWeight) { didChooseTargetWeight = true }
        case .targetMuscles:
            title("Target Muscles", "Select the areas")
            bodyMap(highlight: Array(target)).padding(.top, 56).padding(.bottom, 60)
            chips($target)
        case .avoid:
            title("Muscles to Avoid", "Select the muscles to skip — leave it empty to train everything.")
            bodyMap(highlight: Array(avoid)).padding(.top, 24).padding(.bottom, 28)
            chips($avoid)
        case .summary:
            title("Your Profile", "Check it and fix it if necessary.")
            DSSection {
                summaryRow("Sex", sex.title.localized, .birthDate)
                summaryRow("Age", Plural.years(age), .birthDate)
                summaryRow("Height", "\(height) " + MeasurementFormatter().string(from: UnitLength.centimeters), .height)
                summaryRow("Current Weight", "\(weight) " + weightUnitTitle, .weight)
                summaryRow("Goal", goal?.title.localized ?? "Not Set".localized, .goal)
                summaryRow("Target Weight", "\(targetWeight) " + weightUnitTitle, .targetWeight)
                summaryRow("Target Muscles", target.isEmpty ? "Full Body".localized : target.map { $0.displayName }.sorted().joined(separator: ", "), .targetMuscles)
                summaryRow("Muscles to Avoid", avoid.isEmpty ? "None".localized : avoid.map { $0.displayName }.sorted().joined(separator: ", "), .avoid)
            }
            .padding(.horizontal, 16)
            .padding(.top, 24)
        case .analysis:
            Image(systemName: "checkmark.circle.fill").font(.system(size: 48)).foregroundColor(DS.green).padding(.top, 40)
            title("Analysis Complete", "The data is ready — the plan can be built.").padding(.top, -8)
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
    
    @ViewBuilder
    private var planContent: some View {
        title("Your Plan Is Ready", "Review your preferences, schedule and workouts.")
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Your Preferences").font(.title2.weight(.semibold)).foregroundColor(DS.ink).padding(.horizontal, 12)
                VStack(alignment: .leading, spacing: 4) {
                    bodyMap(highlight: target.isEmpty ? Self.selectableMuscles.filter { !avoid.contains($0) } : Array(target))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                    Text("Focus Areas").font(.footnote).foregroundColor(DS.faint)
                    Text(target.isEmpty ? "Full Body".localized : target.map { $0.displayName }.sorted().joined(separator: ", ")).font(.body).foregroundColor(DS.ink)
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
                        Text("Generated Plan").font(.caption2.weight(.bold)).textCase(.uppercase).foregroundColor(DS.sub)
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
                    }
                    .padding(12)
                    .background(DS.bg, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(DS.line))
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
    
    private func summaryRow(_ title: String, _ value: String, _ step: Step) -> some View {
        Button {
            self.editingFromSummary = true
            self.step = step
        } label: {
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
        .buttonStyle(.plain)
    }
    
    private func next() {
        if editingFromSummary, step.rawValue < Step.summary.rawValue {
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
        case .summary:
            step = .analysis
        case .analysis:
            saveProfile()
            let plan = PlanGenerator.createPlan(context: managedObjectContext, exercises: exerciseStore.shownExercises, goal: goal, avoid: avoid, target: target)
            // Monday, Wednesday, Friday
            for (routine, weekday) in zip(plan.workoutRoutines?.array as? [WorkoutRoutine] ?? [], [2, 4, 6]) { routine.weekdayValues = [weekday] }
            createdPlan = plan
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
    
    private var buttonTitle: String {
        switch step {
        case .summary: return "Looks Good, Continue"
        case .plan: return "Get the Plan"
        default: return "Continue"
        }
    }
    
    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        Capsule().fill(DS.chip)
                        Capsule().fill(DS.accent).frame(width: geometry.size.width * Double(step.rawValue + 1) / Double(Step.allCases.count))
                    }
                }
                .frame(width: 110, height: 4)
                HStack {
                    if step != .goal && step != .plan {
                        DSCircleButton(systemImage: "chevron.left") { self.step = Step(rawValue: self.step.rawValue - 1) ?? .goal }
                    }
                    Spacer()
                    if step != .plan && step != .analysis {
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
            
            ScrollView {
                VStack(spacing: 0) {
                    content
                }
                .frame(maxWidth: .infinity)
                .padding(.bottom, 24)
            }
            .scrollBounceBehavior(.basedOnSize)
            
            DSPrimaryButton(title: buttonTitle.localized, isEnabled: !(step == .goal && goal == nil), action: next)
                .padding(.horizontal, 24)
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
