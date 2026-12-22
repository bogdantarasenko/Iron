//
//  TimerBannerView.swift
//  Sunrise Fit
//
//  Created by Karim Abou Zeid on 14.08.19.
//  Copyright © 2019 Karim Abou Zeid Software. All rights reserved.
//

import SwiftUI
import WorkoutDataKit

struct TimerBannerView: View {
    @EnvironmentObject var restTimerStore: RestTimerStore
    
    @ObservedObject var workout: Workout

    @ObservedObject private var refresher = Refresher()
    
    @State private var activeSheet: SheetType?

    private enum SheetType: Identifiable {
        case restTimer
        case editTime
        
        var id: Self { self }
    }

    private let workoutTimerDurationFormatter: DateComponentsFormatter = {
        let formatter = DateComponentsFormatter()
        formatter.unitsStyle = .positional
        formatter.allowedUnits = [.hour, .minute, .second]
        formatter.zeroFormattingBehavior = .pad
        return formatter
    }()
    
    private var closeSheetButton: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button(role: .close) {
                self.activeSheet = nil
            }
        }
    }
    
    private var editTimeSheet: some View {
        NavigationStack {
            EditCurrentWorkoutTimeView(workout: workout)
                .navigationTitle("Workout Duration")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { closeSheetButton }
        }
    }
    
    private var restTimerSheet: some View {
        NavigationStack {
            RestTimerView().environmentObject(self.restTimerStore)
                .navigationTitle("Rest Timer")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { closeSheetButton }
        }
    }
    
    var body: some View {
        GlassEffectContainer {
            HStack {
                Button(action: {
                    self.activeSheet = .editTime
                }) {
                    HStack {
                        Image(systemName: "clock")
                        Text(workoutTimerDurationFormatter.string(from: workout.safeDuration) ?? "")
                            .font(Font.body.monospacedDigit())
                    }
                }
                .buttonStyle(.glass)

                Spacer()

                Button(action: {
                    self.activeSheet = .restTimer
                }) {
                    let remainingTime = restTimerStore.restTimerRemainingTime
                    HStack {
                        Image(systemName: "timer")
                        if let remainingTime = remainingTime {
                            Text(restTimerDurationFormatter.string(from: abs(remainingTime.rounded(.up))) ?? "")
                                .font(Font.body.monospacedDigit())
                        }
                    }
                    .foregroundColor(remainingTime ?? 0 < 0 ? .red : nil)
                }
                .buttonStyle(.glass)
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .sheet(item: $activeSheet) { sheet in
            if sheet == .editTime {
                self.editTimeSheet
            } else if sheet == .restTimer {
                self.restTimerSheet
            }
        }
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { _ in self.refresher.refresh() }
    }
}

#if DEBUG
struct TimerBannerView_Previews: PreviewProvider {
    static var previews: some View {
        if RestTimerStore.shared.restTimerRemainingTime == nil {
            RestTimerStore.shared.restTimerStart = Date()
            RestTimerStore.shared.restTimerDuration = 10
        }
        return TimerBannerView(workout: MockWorkoutData.metricRandom.currentWorkout)
            .mockEnvironment(weightUnit: .metric)
    }
}
#endif
