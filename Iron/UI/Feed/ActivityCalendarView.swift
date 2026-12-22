//
//  ActivityCalendarView.swift
//  Iron
//
//  Created by Karim Abou Zeid on 05.10.20.
//  Copyright © 2020 Karim Abou Zeid Software. All rights reserved.
//

import SwiftUI
import HorizonCalendar
import WorkoutDataKit
import CoreData

/// Identifies a day of the calendar
struct ActivityDayKey: Hashable, Comparable {
    let year: Int
    let month: Int
    let day: Int
    
    init(_ day: DayComponents) {
        year = day.month.year
        month = day.month.month
        self.day = day.day
    }
    
    init(date: Date, calendar: Calendar) {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        year = components.year!
        month = components.month!
        day = components.day!
    }
    
    static func < (lhs: ActivityDayKey, rhs: ActivityDayKey) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }
    
    /// the workouts of each day, in the order of `workouts`
    static func group<Workouts: Sequence>(workouts: Workouts, calendar: Calendar) -> [ActivityDayKey : [Workout]] where Workouts.Element == Workout {
        Dictionary(grouping: workouts.filter { $0.start != nil }) { ActivityDayKey(date: $0.start!, calendar: calendar) }
    }
}

/// A scrollable month calendar that highlights the days with workouts.
struct ActivityCalendarView: View {
    @Environment(\.calendar) var calendar
    @EnvironmentObject var exerciseStore: ExerciseStore
    
    @FetchRequest(fetchRequest: ActivityCalendarView.fetchRequest) var workoutHistory
    
    @StateObject private var calendarViewProxy = CalendarViewProxy()
    
    private static let NUMBER_OF_DAYS = 4 * 7
    
    /// finished workouts, most recent first
    static var fetchRequest: NSFetchRequest<Workout> {
        let request: NSFetchRequest<Workout> = Workout.fetchRequest()
        request.predicate = NSPredicate(format: "\(#keyPath(Workout.isCurrentWorkout)) != %@", NSNumber(booleanLiteral: true))
        request.sortDescriptors = [NSSortDescriptor(keyPath: \Workout.start, ascending: false)]
        return request
    }
    
    private let onSelectWorkout: (Workout) -> Void
    
    init(onSelectWorkout: @escaping (Workout) -> Void = { _ in }) {
        self.onSelectWorkout = onSelectWorkout
    }
    
    /// from the month of the first workout until today
    private var visibleDateRange: ClosedRange<Date> {
        // NOTE: the range has to be stable between updates, the calendar drops a pending scroll when it changes
        let today = calendar.startOfDay(for: Date())
        let firstWorkoutStart = workoutHistory.last(where: { $0.start != nil })?.start
        return min(firstWorkoutStart.map { calendar.startOfDay(for: $0) } ?? today, today)...today
    }
    
    private var numberOfWorkoutsInLastDays: Int {
        let cutoff = calendar.startOfDay(for: calendar.date(byAdding: .day, value: -(Self.NUMBER_OF_DAYS - 1), to: Date())!)
        return workoutHistory.filter { ($0.start ?? .distantPast) >= cutoff }.count
    }
    
    private var monthDateFormatter: DateFormatter {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = calendar.locale
        formatter.setLocalizedDateFormatFromTemplate("MMMM yyyy")
        return formatter
    }
    
    var body: some View {
        let workoutsByDay = ActivityDayKey.group(workouts: workoutHistory, calendar: calendar)
        let colorsByDay = workoutsByDay.compactMapValues { $0.first?.muscleGroupColor(in: exerciseStore.exercises) }
        let today = ActivityDayKey(date: Date(), calendar: calendar)
        let monthDateFormatter = self.monthDateFormatter
        let weekDaySymbols = calendar.shortStandaloneWeekdaySymbols
        let calendar = self.calendar
        
        CalendarViewRepresentable(
            calendar: calendar,
            visibleDateRange: visibleDateRange,
            monthsLayout: .vertical,
            dataDependency: Set(workoutsByDay.keys),
            proxy: calendarViewProxy
        )
        .backgroundColor(.clear)
        .layoutMargins(.init(top: 8, leading: 16, bottom: 16, trailing: 16))
        .interMonthSpacing(24)
        .verticalDayMargin(6)
        .horizontalDayMargin(6)
        .monthHeaders { month in
            HStack {
                Text(monthDateFormatter.string(from: calendar.date(from: month.components)!))
                    .font(.title3)
                    .bold()
                Spacer()
            }
            .padding(.vertical, 8)
            .accessibilityAddTraits(.isHeader)
        }
        .dayOfWeekHeaders { _, weekdayIndex in
            Text(weekDaySymbols[weekdayIndex])
                .font(.subheadline)
                .bold()
                .foregroundColor(.secondary)
        }
        .days { day in
            let key = ActivityDayKey(day)
            ActivityCalendarCell(day: day.day, color: colorsByDay[key], isToday: key == today)
                .opacity(key > today ? 0.4 : 1) // days in the future
        }
        .onDaySelection { day in
            guard let workout = workoutsByDay[ActivityDayKey(day)]?.first else { return }
            self.onSelectWorkout(workout)
        }
        .onAppear {
            // start at the current month
            calendarViewProxy.scrollToMonth(containing: calendar.startOfDay(for: Date()), scrollPosition: .firstFullyVisiblePosition, animated: false)
        }
        .navigationSubtitle("\(numberOfWorkoutsInLastDays) workouts in the last \(Self.NUMBER_OF_DAYS) days")
    }
}

private struct ActivityCalendarCell: View {
    let day: Int
    /// the color of the day's workout, or `nil` if there was no workout
    let color: Color?
    let isToday: Bool
    
    var body: some View {
        Circle()
            .foregroundColor(color ?? Color(.systemFill))
            .overlay(
                Text(String(day))
                    .bold()
                    .foregroundColor(color != nil ? .white : .secondary)
            )
            .overlay(
                Group {
                    if isToday {
                        Circle()
                            .strokeBorder(Color(.tertiaryLabel), lineWidth: 3)
                    }
                }
            )
            .aspectRatio(1, contentMode: .fit)
    }
}

#if DEBUG
struct ActivityCalendarView_Previews: PreviewProvider {
    static var previews: some View {
        NavigationStack {
            ActivityCalendarView()
                .navigationTitle("Activity")
                .navigationBarTitleDisplayMode(.inline)
        }
        .mockEnvironment(weightUnit: .metric)
    }
}
#endif
