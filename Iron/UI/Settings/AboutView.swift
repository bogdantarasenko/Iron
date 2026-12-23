//
//  AboutView.swift
//  Iron
//
//  Created by Karim Abou Zeid on 04.03.20.
//  Copyright © 2020 Karim Abou Zeid Software. All rights reserved.
//

import SwiftUI

struct AboutView: View {
    var body: some View {
        List {
            HStack {
                Image("AppIconRounded")
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(height: 80)
                
                VStack(alignment: .leading, spacing: 4) {
                    Text("GPTTrainer \(versionString)")
                        .font(.headline)
                    
                    Text("by Karim Abou Zeid")
                        .font(.subheadline)
                }
                .padding()
            }
            .listRowBackground(Color.clear)
            
            Section {
                Button(action: {
                    UIApplication.shared.open(URL(string: "https://github.com/kabouzeid/Iron")!)
                }) {
                    Label("Source Code", image: "github.fill")
                }
                
                Button(action: {
                    UIApplication.shared.open(URL(string: "https://twitter.com/kacodes")!)
                }) {
                    Label("@kacodes", image: "twitter.fill")
                }
                
                Button(action: {
                    UIApplication.shared.open(URL(string: "https://ka.codes")!)
                }) {
                    Label("Website", systemImage: "globe")
                }
            }
            
            Section {
                Button(action: {
                    UIApplication.shared.open(URL(string: "https://github.com/melihcolpan/MuscleMap")!)
                }) {
                    Label("Muscle Map by Melih Colpan (MIT)", systemImage: "figure.arms.open")
                }
            }
            
            Section(footer: Text(verbatim: ExerciseMedia.attribution)) {
                Button(action: {
                    UIApplication.shared.open(URL(string: "https://gymvisual.com/")!)
                }) {
                    Label("Exercise Animations by Gym visual", systemImage: "play.rectangle")
                }
            }
            
            Section {
                Button {
                    UIApplication.shared.open(URL(string: "https://iron.ka.codes/privacy.html")!)
                } label: {
                    Label("Privacy Policy", systemImage: "hand.raised")
                }
            }
        }
        .navigationTitle("About")
        .navigationBarTitleDisplayMode(.inline)
    }
    
    private var versionString: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
        #if DEBUG
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String
        return "\(version ?? "?") (\(build ?? "?")) DEBUG"
        #else
        return "\(version ?? "?")"
        #endif
    }
}

#if DEBUG
struct AboutView_Previews: PreviewProvider {
    static var previews: some View {
        NavigationStack {
            AboutView().mockEnvironment(weightUnit: .metric)
        }
    }
}
#endif
