//
//  SettingsView.swift
//  Sunrise Fit
//
//  Created by Karim Abou Zeid on 11.07.19.
//  Copyright © 2019 Karim Abou Zeid Software. All rights reserved.
//

import SwiftUI
import MessageUI
import StoreKit
import HealthKit
import WorkoutDataKit

struct SettingsView : View {
    @EnvironmentObject var settingsStore: SettingsStore
    
    private var mainSection: some View {
        Section {
            NavigationLink(destination: GeneralSettingsView()) {
                Text("General")
            }
            
            if HealthSettingsView.isSupported {
                NavigationLink(destination: HealthSettingsView()) {
                    Text("Apple Health")
                }
            }
            
            if WatchSettingsView.isSupported {
                NavigationLink(destination: WatchSettingsView()) {
                    Text("Apple Watch")
                }
            }
            
            NavigationLink(destination: BackupAndExportView()) {
                Text("Backup & Export")
            }
        }
    }
    
    @State private var showSupportMailAlert = false // if mail client is not configured
    private var aboutRatingAndSupportSection: some View {
        Section {
            NavigationLink(destination: AboutView()) {
                Text("About")
            }

            Button(action: {
                guard let writeReviewURL = URL(string: "https://itunes.apple.com/app/id1479893244?action=write-review") else { return }
                UIApplication.shared.open(writeReviewURL)
            }) {
                HStack {
                    Text("Rate GPTrainer")
                    Spacer()
                    Image(systemName: "star")
                }
            }
            
            Button(action: {
                guard MFMailComposeViewController.canSendMail() else {
                    self.showSupportMailAlert = true // fallback
                    return
                }
                
                let mail = MFMailComposeViewController()
                mail.mailComposeDelegate = MailCloseDelegate.shared
                mail.setToRecipients(["iron@ka.codes"])
                
                // TODO: replace this hack with a proper way to retreive the rootViewController
                guard let rootVC = UIApplication.shared.activeSceneKeyWindow?.rootViewController else { return }
                rootVC.present(mail, animated: true)
            }) {
                HStack {
                    Text("Send Feedback")
                    Spacer()
                    Image(systemName: "paperplane")
                }
            }
            .alert(isPresented: $showSupportMailAlert) {
                Alert(title: Text("Support E-Mail"), message: Text("iron@ka.codes"))
            }
        }
    }
    
    #if DEBUG
    private var developerSettings: some View {
        Section {
            NavigationLink(destination: DeveloperSettings()) {
                Text("Developer")
            }
        }
    }
    #endif

    @Environment(\.dismiss) private var dismiss
    
    private func restTime(_ title: String, _ subtitle: String, _ value: Binding<TimeInterval>) -> some View {
        DSRow(title: title.localized, subtitle: subtitle.localized) {
            DSStepper(text: String(format: "%d:%02d", Int(value.wrappedValue) / 60, Int(value.wrappedValue) % 60)) {
                value.wrappedValue = max(value.wrappedValue - 15, 15)
            } onIncrement: {
                value.wrappedValue = min(value.wrappedValue + 15, 600)
            }
        }
    }
    
    private func link<Destination: View>(_ title: String, _ subtitle: String? = nil, value: String? = nil, destination: Destination) -> some View {
        NavigationLink(destination: destination) {
            DSRow(title: title.localized, subtitle: subtitle?.localized) {
                if let value = value { Text(value).font(.callout).foregroundColor(DS.sub) }
                DSChevron()
            }
        }
        .buttonStyle(.plain)
    }
    
    @Environment(\.requestReview) private var requestReview
    @AppStorage(RestSettings.autoStartKey) private var autoStartRestTimer = true
    @AppStorage(RestSettings.betweenExercisesKey) private var restBetweenExercises: TimeInterval = RestSettings.defaultBetweenExercises
    @AppStorage(AppCalendar.firstWeekdayKey) private var firstWeekday = 0
    @AppStorage("supportID") private var supportID = UUID().uuidString.lowercased()
    
    private var isHealthConnected: Bool {
        HKHealthStore().authorizationStatus(for: .workoutType()) == .sharingAuthorized
    }
    
    private var version: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
    }
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                DSNavBar(title: "Settings".localized) {
                    DSCircleButton(systemImage: "chevron.left") { self.dismiss() }
                } trailing: { EmptyView() }
                
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        if HealthSettingsView.isSupported {
                            DSSection(title: "Health and Activity".localized) {
                                link("Apple Health", "Activity calories and workouts", value: (isHealthConnected ? "Connected" : "Not Connected").localized, destination: HealthSettingsView())
                            }
                        }
                        DSSection(title: "Workout Settings".localized) {
                            DSRow(title: "Rest Timer".localized, subtitle: "Start after a set is completed".localized) {
                                Toggle("", isOn: $autoStartRestTimer).labelsHidden()
                            }
                            restTime("Rest Between Sets", "If the workout doesn't set a rest time", Binding(get: { settingsStore.defaultRestTime }, set: {
                                // one value for all kinds of exercises
                                settingsStore.defaultRestTime = $0
                                settingsStore.defaultRestTimeDumbbellBased = $0
                                settingsStore.defaultRestTimeBarbellBased = $0
                            }))
                            restTime("Rest Between Exercises", "After the last set of an exercise", $restBetweenExercises)
                        }
                        DSSection(title: "App Settings".localized) {
                            DSRow(title: "Units".localized) {
                                DSSegmented(items: [(WeightUnit.metric, "Metric".localized), (WeightUnit.imperial, "Imperial".localized)], selection: $settingsStore.weightUnit)
                                    .frame(width: 208)
                            }
                            DSRow(title: "Week Start".localized, subtitle: "In the workout calendar".localized) {
                                DSSegmented(items: [(2, "Mon".localized), (1, "Sun".localized)], selection: Binding(get: { AppCalendar.current.firstWeekday == 1 ? 1 : 2 }, set: { firstWeekday = $0 }))
                                    .frame(width: 104)
                            }
                            Button {
                                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                            } label: {
                                DSRow(title: "Language".localized) {
                                    Text(Locale.current.localizedString(forLanguageCode: Bundle.main.preferredLocalizations.first ?? "en")?.capitalized ?? "").font(.callout).foregroundColor(DS.sub)
                                    DSChevron()
                                }
                            }
                            .buttonStyle(.plain)
                            DSRow(title: "Appearance".localized, subtitle: "Theme and app icon".localized) {
                                Text("Dark").font(.callout).foregroundColor(DS.sub)
                            }
                        }
                        DSSection(title: "Data and Devices".localized) {
                            link("General", "One rep max and more", destination: GeneralSettingsView())
                            if WatchSettingsView.isSupported {
                                link("Apple Watch", destination: WatchSettingsView())
                            }
                            link("Backup & Export", "Backups of your workouts", destination: BackupAndExportView())
                        }
                        DSSection(title: "Rate GPTrainer".localized) {
                            Button { requestReview() } label: {
                                DSRow(title: "Enjoying GPTrainer?".localized, subtitle: "Your App Store review helps us get better.".localized) { DSChevron() }
                            }
                            .buttonStyle(.plain)
                        }
                        DSSection(title: "Support and About".localized) {
                            Button {
                                guard MFMailComposeViewController.canSendMail() else {
                                    self.showSupportMailAlert = true // fallback
                                    return
                                }
                                let mail = MFMailComposeViewController()
                                mail.mailComposeDelegate = MailCloseDelegate.shared
                                mail.setToRecipients(["iron@ka.codes"])
                                guard let rootVC = UIApplication.shared.activeSceneKeyWindow?.rootViewController else { return }
                                rootVC.present(mail, animated: true)
                            } label: {
                                DSRow(title: "Contact Support".localized, subtitle: "E-Mail".localized) { DSChevron() }
                            }
                            .buttonStyle(.plain)
                            ShareLink(item: URL(string: "https://github.com/bogdantarasenko/Iron")!) {
                                DSRow(title: "Invite a Friend".localized) { DSChevron() }
                            }
                            .buttonStyle(.plain)
                            link("About", destination: AboutView())
                            DSRow(title: "Support ID".localized, subtitle: supportID, titleColor: DS.sub, titleFont: .caption) {
                                Button {
                                    UIPasteboard.general.string = supportID
                                } label: {
                                    DSChip(text: "Copy".localized, font: .subheadline.weight(.semibold))
                                }
                                .buttonStyle(.plain)
                            }
                            DSRow(title: "GPTrainer Version".localized, subtitle: version) { EmptyView() }
                        }
                        #if DEBUG
                        DSSection(title: "Developer") {
                            link("Developer Settings", destination: DeveloperSettings())
                        }
                        #endif
                    }
                    .padding(.horizontal, DS.screenPadding)
                    .padding(.top, 20)
                    .padding(.bottom, 40)
                }
            }
            .dsScreen()
            .alert(isPresented: $showSupportMailAlert) {
                Alert(title: Text("Support E-Mail"), message: Text("iron@ka.codes"))
            }
        }
    }
}

// hack because we can't store it in the View
private class MailCloseDelegate: NSObject, MFMailComposeViewControllerDelegate {
    static let shared = MailCloseDelegate()
    
    func mailComposeController(_ controller: MFMailComposeViewController, didFinishWith result: MFMailComposeResult, error: Error?) {
        controller.dismiss(animated: true)
    }
}

#if DEBUG
struct SettingsView_Previews: PreviewProvider {
    static var previews: some View {
        SettingsView()
            .mockEnvironment(weightUnit: .metric)
    }
}
#endif
