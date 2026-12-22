//
//  ActivityCalendarViewCell.swift
//  Iron
//
//  Created by Karim Abou Zeid on 05.10.20.
//  Copyright © 2020 Karim Abou Zeid Software. All rights reserved.
//

import SwiftUI
import WorkoutDataKit

/// A strip with the most recent days, and a button that opens the month calendar.
struct ActivityCalendarViewCell: View {
    @Environment(\.calendar) var calendar
    @EnvironmentObject var exerciseStore: ExerciseStore
    
    var onSelectWorkout: (Workout) -> Void = { _ in }
    
    @FetchRequest(fetchRequest: ActivityCalendarView.fetchRequest) var workoutHistory
    
    @State private var showingCalendar = false
    
    private static let NUMBER_OF_DAYS = 8 * 7
    private static let VISIBLE_DAYS = 5
    private static let CORNER_RADIUS: CGFloat = 28
    
    /// the most recent days, today is the last one
    private var days: [Date] {
        let today = calendar.startOfDay(for: Date())
        return (0..<Self.NUMBER_OF_DAYS).reversed().compactMap { calendar.date(byAdding: .day, value: -$0, to: today) }
    }
    
    private var monthSymbol: String {
        calendar.shortStandaloneMonthSymbols[calendar.component(.month, from: Date()) - 1]
    }
    
    private func weekDaySymbol(for date: Date) -> String {
        calendar.shortStandaloneWeekdaySymbols[calendar.component(.weekday, from: date) - 1]
    }
    
    private func dayView(date: Date, workout: Workout?) -> some View {
        let isToday = calendar.isDateInToday(date)
        return Button(action: {
            guard let workout = workout else { return }
            self.onSelectWorkout(workout)
        }) {
            VStack(spacing: 8) {
                ZStack {
                    Text("Mon").hidden() // placeholder for the height
                    if isToday {
                        Image(systemName: "sparkle")
                            .foregroundColor(.orange)
                    } else {
                        Text(weekDaySymbol(for: date))
                            .textCase(.uppercase)
                            .foregroundColor(.secondary)
                    }
                }
                .font(.caption)
                
                ZStack {
                    Circle()
                        .foregroundColor(workout?.muscleGroupColor(in: exerciseStore.exercises) ?? Color(.systemFill))
                    if workout != nil {
                        Image(systemName: "dumbbell.fill")
                            .font(.caption)
                            .foregroundColor(.white)
                    }
                }
                .frame(width: 36, height: 36)
                
                Text(String(calendar.component(.day, from: date)))
                    .font(Font.headline.monospacedDigit())
                    .foregroundColor(workout != nil ? .primary : .secondary)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(date, style: .date))
        .accessibilityValue(workout != nil ? "Workout" : "No workout")
    }
    
    private var dayStrip: some View {
        let workoutsByDay = ActivityDayKey.group(workouts: workoutHistory, calendar: calendar)
        return ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(days, id: \.self) { date in
                    dayView(date: date, workout: workoutsByDay[ActivityDayKey(date: date, calendar: calendar)]?.first)
                        .containerRelativeFrame(.horizontal, count: Self.VISIBLE_DAYS, spacing: 0)
                }
            }
            .scrollTargetLayout()
        }
        .scrollIndicators(.hidden)
        .scrollTargetBehavior(.viewAligned)
        .defaultScrollAnchor(.trailing)
        .padding(.vertical, 14)
        .clipShape(RoundedRectangle(cornerRadius: Self.CORNER_RADIUS, style: .continuous))
        .glassEffect(.regular, in: .rect(cornerRadius: Self.CORNER_RADIUS))
    }
    
    private var calendarButton: some View {
        Button(action: {
            self.showingCalendar = true
        }) {
            VStack(spacing: 8) {
                Image(systemName: "calendar")
                    .font(.title2)
                Text(monthSymbol)
                    .font(.caption)
                    .textCase(.uppercase)
                    .foregroundColor(.secondary)
            }
            .frame(width: 64)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: Self.CORNER_RADIUS))
        .accessibilityLabel("Calendar")
    }
    
    var body: some View {
        GlassEffectContainer(spacing: 8) {
            HStack(spacing: 8) {
                dayStrip
                calendarButton
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .sheet(isPresented: $showingCalendar) {
            ActivityCalendarSheet(onSelectWorkout: onSelectWorkout)
        }
    }
}

private struct ActivityCalendarSheet: View {
    @Environment(\.dismiss) private var dismiss
    
    let onSelectWorkout: (Workout) -> Void
    
    var body: some View {
        NavigationStack {
            ActivityCalendarView(onSelectWorkout: { workout in
                self.dismiss()
                self.onSelectWorkout(workout)
            })
            .navigationTitle("Activity")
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

#if DEBUG
struct ActivityCalendarViewCell_Previews: PreviewProvider {
    static var previews: some View {
        List {
            ActivityCalendarViewCell()
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
        }
        .listStyle(.insetGrouped)
        .mockEnvironment(weightUnit: .metric)
    }
}
#endif
