//
//  WorkoutPlan.swift
//  WorkoutDataKit
//
//  Created by Karim Abou Zeid on 21.12.19.
//  Copyright © 2019 Karim Abou Zeid Software. All rights reserved.
//

import CoreData

extension WorkoutRoutine {
    public var id: NSManagedObjectID { self.objectID }
}

public class WorkoutRoutine: NSManagedObject, Codable {
    public class func create(context: NSManagedObjectContext) -> WorkoutRoutine {
        let workoutRoutine = WorkoutRoutine(context: context)
        workoutRoutine.uuid = UUID()
        return workoutRoutine
    }
    
    public var fallbackTitle: String? {
        guard let index = workoutPlan?.workoutRoutines?.index(of: self), index != NSNotFound else { return nil }
        guard let letters = toLetters(from: index) else { return nil }
        return String(format: "Routine %@".localized, letters)
    }
    
    private func toLetters(from index: Int) -> String? {
        guard index >= 0 else { return nil }

        let quotient: Int = index / 26
        let remainder: Int = index % 26
        
        guard let scalar = UnicodeScalar(Int(UnicodeScalar("A").value) + remainder) else {
            assertionFailure("This should never happen")
            return nil
        }
        let letter = String(Character(scalar))
        
        if quotient == 0 {
            return letter
        }
        
        guard let prefix = toLetters(from: quotient - 1) else { return nil }
        return prefix + letter
    }

    
    public var displayTitle: String {
        title ?? fallbackTitle ?? "Workout Routine".localized
    }
    
    public func subtitle(in exercises: [Exercise]) -> String {
        let s = workoutRoutineExercises?
            .compactMap { $0 as? WorkoutRoutineExercise }
            .compactMap { $0.exercise(in: exercises)?.title }
            .joined(separator: ", ") ?? ""
        
        return s.isEmpty ? "Empty".localized : s
    }
    
    /// The days of the week (1 = Sunday, like `Calendar`) on which the routine is planned.
    public var weekdayValues: Set<Int> {
        get {
            Set((weekdays ?? "").split(separator: ",").compactMap { Int($0) }.filter { (1...7).contains($0) })
        }
        set {
            weekdays = newValue.isEmpty ? nil : newValue.sorted().map { String($0) }.joined(separator: ",")
        }
    }
    
    /// Repeat the routine every n days instead of on fixed weekdays, stored as "every:n".
    public var intervalDays: Int? {
        get {
            guard let weekdays = weekdays, weekdays.hasPrefix("every:") else { return nil }
            return Int(weekdays.dropFirst("every:".count))
        }
        set {
            weekdays = newValue.map { "every:\(max($0, 1))" }
        }
    }
    
    public func isPlanned(on date: Date, calendar: Calendar = .current) -> Bool {
        if let interval = intervalDays {
            let last = (workouts as? Set<Workout>)?.compactMap { $0.start }.max()
            guard let last = last else { return true }
            let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: last), to: calendar.startOfDay(for: date)).day ?? 0
            return days >= interval
        }
        return weekdayValues.contains(calendar.component(.weekday, from: date))
    }
    
    public func createWorkout(context: NSManagedObjectContext) -> Workout {
        let workout = Workout.create(context: context)
        workout.comment = self.comment
        // NOTE: don't set title here, it should be inferred automatically by the relation ship
        
        if let workoutRoutineExercises = workoutRoutineExercises?.compactMap({ $0 as? WorkoutRoutineExercise }) {
            // copy the exercises
            for workoutRoutineExercise in workoutRoutineExercises {
                let workoutExercise = WorkoutExercise.create(context: context)
                workout.addToWorkoutExercises(workoutExercise)
                workoutExercise.exerciseUuid = workoutRoutineExercise.exerciseUuid
                workoutExercise.comment = workoutRoutineExercise.comment
                workoutExercise.supersetWithNext = workoutRoutineExercise.supersetWithNext
                if includesWarmUp, (workoutRoutineExercise.workoutRoutineSets?.count ?? 0) > 0 {
                    // a lighter set before the working sets
                    let warmUpSet = WorkoutSet.create(context: context)
                    warmUpSet.workoutExercise = workoutExercise
                    warmUpSet.isCompleted = false
                    warmUpSet.tagValue = .warmUp
                }
                
                if let workoutRoutineSets = workoutRoutineExercise.workoutRoutineSets?.compactMap({ $0 as? WorkoutRoutineSet }) {
                    // copy the sets
                    for workoutRoutineSet in workoutRoutineSets {
                        let workoutSet = WorkoutSet.create(context: context)
                        workoutSet.workoutExercise = workoutExercise
                        workoutSet.isCompleted = false
                        workoutSet.maxTargetRepetitions = workoutRoutineSet.maxRepetitions
                        workoutSet.minTargetRepetitions = workoutRoutineSet.minRepetitions
                        workoutSet.weight = workoutRoutineSet.weight // the programmed weight, if any
                        workoutSet.tagValue = workoutRoutineSet.tagValue
                        workoutSet.comment = workoutRoutineSet.comment
                    }
                }
            }
        }
        
        addToWorkouts(workout)
        return workout
    }
    
    // MARK: - Codable
    
       private enum CodingKeys: String, CodingKey {
           case uuid
           case title
           case comment
           case weekdays
           case includesWarmUp
           case exercises
       }
       
       required convenience public init(from decoder: Decoder) throws {
           guard let contextKey = CodingUserInfoKey.managedObjectContextKey,
               let context = decoder.userInfo[contextKey] as? NSManagedObjectContext,
               let entity = NSEntityDescription.entity(forEntityName: "WorkoutRoutine", in: context)
               else {
               throw CodingUserInfoKey.DecodingError.managedObjectContextMissing
           }
           self.init(entity: entity, insertInto: context)
           
           let container = try decoder.container(keyedBy: CodingKeys.self)
           uuid = try container.decodeIfPresent(UUID.self, forKey: .uuid) ?? UUID() // make sure we always have an UUID
           title = try container.decodeIfPresent(String.self, forKey: .title)
           comment = try container.decodeIfPresent(String.self, forKey: .comment)
           weekdays = try container.decodeIfPresent(String.self, forKey: .weekdays)
           includesWarmUp = try container.decodeIfPresent(Bool.self, forKey: .includesWarmUp) ?? false
           workoutRoutineExercises = NSOrderedSet(array: try container.decodeIfPresent([WorkoutRoutineExercise].self, forKey: .exercises) ?? [])
       }
       
       public func encode(to encoder: Encoder) throws {
           var container = encoder.container(keyedBy: CodingKeys.self)
           try container.encode(uuid ?? UUID(), forKey: .uuid)
           try container.encodeIfPresent(title, forKey: .title)
           try container.encodeIfPresent(comment, forKey: .comment)
           try container.encodeIfPresent(weekdays, forKey: .weekdays)
           if includesWarmUp {
               try container.encode(true, forKey: .includesWarmUp)
           }
           try container.encodeIfPresent(workoutRoutineExercises?.array.compactMap { $0 as? WorkoutRoutineExercise }, forKey: .exercises)
       }
}
