//
//  SettingsView.swift
//  Sunrise Fit
//
//  Created by Karim Abou Zeid on 11.07.19.
//  Copyright © 2019 Karim Abou Zeid Software. All rights reserved.
//

import SwiftUI
import MessageUI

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
                    Text("Rate GPTTrainer")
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
            DSStepper(text: restTimerDurationFormatter.string(from: value.wrappedValue) ?? "") {
                value.wrappedValue = max(value.wrappedValue - 15, 15)
            } onIncrement: {
                value.wrappedValue = min(value.wrappedValue + 15, 600)
            }
        }
    }
    
    private func link<Destination: View>(_ title: String, _ subtitle: String? = nil, value: String? = nil, destination: Destination) -> some View {
        NavigationLink(destination: destination) {
            DSRow(title: title.localized, subtitle: subtitle?.localized) {
                if let value = value { Text(value).font(.subheadline).foregroundColor(DS.sub) }
                DSChevron()
            }
        }
        .buttonStyle(.plain)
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
                                link("Apple Health", "Workouts and body weight", destination: HealthSettingsView())
                            }
                        }
                        DSSection(title: "Workout Settings".localized) {
                            DSRow(title: "Rest Timer".localized, subtitle: "Keep running after the time is up".localized) {
                                Toggle("", isOn: Binding(get: { settingsStore.keepRestTimerRunning }, set: {
                                    settingsStore.keepRestTimerRunning = $0
                                    RestTimerStore.shared.notifyKeepRestTimerRunningChanged()
                                })).labelsHidden()
                            }
                            restTime("Rest Between Sets", "For exercises without a barbell or dumbbells", $settingsStore.defaultRestTime)
                            restTime("Rest: Dumbbells", "After a set with dumbbells", $settingsStore.defaultRestTimeDumbbellBased)
                            restTime("Rest: Barbell", "After a set with a barbell", $settingsStore.defaultRestTimeBarbellBased)
                        }
                        DSSection(title: "App Settings".localized) {
                            DSRow(title: "Units".localized) {
                                DSSegmented(items: [(WeightUnit.metric, "Metric".localized), (WeightUnit.imperial, "Imperial".localized)], selection: $settingsStore.weightUnit)
                                    .frame(width: 208)
                            }
                            Button {
                                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                            } label: {
                                DSRow(title: "Language".localized) {
                                    Text(Locale.current.localizedString(forLanguageCode: Bundle.main.preferredLocalizations.first ?? "en")?.capitalized ?? "").font(.subheadline).foregroundColor(DS.sub)
                                    DSChevron()
                                }
                            }
                            .buttonStyle(.plain)
                            link("General", "One rep max and more", destination: GeneralSettingsView())
                            if WatchSettingsView.isSupported {
                                link("Apple Watch", destination: WatchSettingsView())
                            }
                            link("Backup & Export", "Backups of your workouts", destination: BackupAndExportView())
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
                            link("About", destination: AboutView())
                            DSRow(title: "Version".localized, subtitle: version) { EmptyView() }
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
