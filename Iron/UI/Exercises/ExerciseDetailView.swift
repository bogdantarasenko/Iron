//
//  ExerciseDetailView.swift
//  Sunrise Fit
//
//  Created by Karim Abou Zeid on 04.07.19.
//  Copyright © 2019 Karim Abou Zeid Software. All rights reserved.
//

import SwiftUI
import WorkoutDataKit

struct ExerciseDetailView : View {
    @EnvironmentObject var settingsStore: SettingsStore
    @EnvironmentObject var exerciseStore: ExerciseStore
    @Environment(\.managedObjectContext) var managedObjectContext
    var exercise: Exercise
    
    @State private var activeSheet: SheetType?
    
    private enum SheetType: Identifiable {
        case statistics
        case history
        case editExercise
        case duplicateExercise
        
        var id: Self { self }
    }
    
    private func sheetView(type: SheetType) -> AnyView {
        switch type {
        case .history:
            return exerciseHistorySheet.typeErased
        case .statistics:
            return exerciseStatisticsSheet.typeErased
        case .editExercise:
            return EditCustomExerciseSheet(exercise: exercise)
                .environmentObject(self.exerciseStore)
                .typeErased
        case .duplicateExercise:
            return CreateCustomExerciseSheet(copying: exercise)
                .environmentObject(self.exerciseStore)
                .typeErased
        }
    }
    
    private func pdfToImage(url: URL, fit: CGSize) -> UIImage? {
        guard let document = CGPDFDocument(url as CFURL) else { return nil }
        guard let page = document.page(at: 1) else { return nil }
        
        let pageRect = page.getBoxRect(.mediaBox)
        let scale = min(fit.width / pageRect.width, fit.height / pageRect.height)
        let size = CGSize(width: pageRect.width * scale, height: pageRect.height * scale)
        guard size.width > 0, size.height > 0 else { return nil } // the geometry can be empty during the first layout pass
        
        let renderer = UIGraphicsImageRenderer(size: size)
        let img = renderer.image { ctx in
            // flip
            ctx.cgContext.translateBy(x: 0, y: size.height)
            ctx.cgContext.scaleBy(x: 1, y: -1)
            
            // aspect fit
            ctx.cgContext.scaleBy(x: scale, y: scale)
            
            // draw
            ctx.cgContext.drawPDFPage(page)
        }
        
        return img
    }

    private func exerciseImages(width: CGFloat, height: CGFloat) -> [UIImage] {
        exercise.pdfPaths
            .map { ExerciseStore.defaultBuiltInExercisesResourceURL.appendingPathComponent($0) }
            .compactMap { pdfToImage(url: $0, fit: CGSize(width: width, height: height)) }
            .compactMap { $0.tinted(with: .label) }
    }
    
    private func imageHeight(geometry: GeometryProxy) -> CGFloat {
        min(geometry.size.width, (geometry.size.height - geometry.safeAreaInsets.top - geometry.safeAreaInsets.bottom) * 0.7)
    }
    
    private var closeSheetButton: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button(role: .close) {
                self.activeSheet = nil
            }
        }
    }
    
    private var exerciseHistorySheet: some View {
        NavigationStack {
            ExerciseHistoryView(exercise: self.exercise)
                .navigationTitle("History")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { closeSheetButton }
                .environmentObject(self.settingsStore)
                .environment(\.managedObjectContext, self.managedObjectContext)
        }
    }
    
    private var exerciseStatisticsSheet: some View {
        NavigationStack {
            ExerciseStatisticsView(exercise: self.exercise)
                .navigationTitle("Statistics")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { closeSheetButton }
                .environmentObject(self.settingsStore)
                .environment(\.managedObjectContext, self.managedObjectContext)
        }
    }
    
    private func imageSection(geometry: GeometryProxy) -> some View {
        Section {
            if let animationURL = ExerciseMedia.animationURL(for: exercise) {
                // the animations are square and have their own background, so they fill the whole row
                ExerciseAnimationView(url: animationURL) {
                    self.animatedImages(geometry: geometry)
                        .padding()
                }
                .frame(height: self.imageHeight(geometry: geometry))
                .listRowInsets(EdgeInsets())
            } else {
                self.animatedImages(geometry: geometry)
                    .frame(height: self.imageHeight(geometry: geometry))
            }
        }
    }
    
    private func animatedImages(geometry: GeometryProxy) -> some View {
        AnimatedImageView(uiImages: self.exerciseImages(width: geometry.size.width, height: self.imageHeight(geometry: geometry)), duration: 2)
    }
    
    private var descriptionSection: some View {
        Section {
            Text(self.exercise.description!)
                .lineLimit(nil)
        }
    }
    
    private var muscleSection: some View {
        Section(header: Text("Muscles")) {
            if !ExerciseMuscleMapView(exercise: exercise).isEmpty {
                ExerciseMuscleMapView(exercise: exercise)
                    .frame(height: 220)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            }
            ForEach(self.exercise.primaryMuscleCommonName, id: \.hashValue) { primaryMuscle in
                HStack {
                    Text(primaryMuscle.capitalized.localized)
                    Spacer()
                    Text("Primary")
                        .foregroundColor(.secondary)
                }
            }
            ForEach(self.exercise.secondaryMuscleCommonName, id: \.hashValue) { secondaryMuscle in
                HStack {
                    Text(secondaryMuscle.capitalized.localized)
                    Spacer()
                    Text("Secondary")
                        .foregroundColor(.secondary)
                }
            }
        }
    }
    
    private var stepsSection: some View {
        Section(header: Text("Steps")) {
            ForEach(self.exercise.steps, id: \.hashValue) { step in
                Text(step as String)
                    .lineLimit(nil)
            }
        }
    }
    
    private var tipsSection: some View {
        Section(header: Text("Tips")) {
            ForEach(self.exercise.tips, id: \.hashValue) { tip in
                Text(tip as String)
                    .lineLimit(nil)
            }
        }
    }
    
    private var referencesSection: some View {
        Section(header: Text("References")) {
            ForEach(self.exercise.references, id: \.hashValue) { reference in
                Button(reference as String) {
                    if let url = URL(string: reference) {
                        UIApplication.shared.open(url)
                    }
                }
            }
        }
    }
    
    private var aliasSection: some View {
        Section(header: Text("Also known as")) {
            ForEach(self.exercise.alias, id: \.hashValue) { alias in
                Text(alias)
            }
        }
    }
    
    @ViewBuilder
    private var options: some View {
        Button("History", systemImage: "clock") {
            self.activeSheet = .history
        }
        Button("Statistics", systemImage: "chart.bar") {
            self.activeSheet = .statistics
        }
        Button("Duplicate", systemImage: "doc.on.doc") {
            self.activeSheet = .duplicateExercise
        }
        if exerciseStore.isHidden(exercise: exercise) {
            Button("Unhide", systemImage: "eye") {
                self.exerciseStore.show(exercise: self.exercise)
            }
        } else if !exercise.isCustom {
            Button("Hide", systemImage: "eye.slash") {
                self.exerciseStore.hide(exercise: self.exercise)
            }
        }
    }
    
    var body: some View {
        GeometryReader { geometry in
            List {
                if !self.exercise.pdfPaths.isEmpty || ExerciseMedia.animationURL(for: self.exercise) != nil {
                    self.imageSection(geometry: geometry)
                }

                if self.exercise.description != nil {
                    self.descriptionSection
                }

                if !(self.exercise.primaryMuscleCommonName.isEmpty && self.exercise.secondaryMuscleCommonName.isEmpty) {
                    self.muscleSection
                }

                if !self.exercise.steps.isEmpty {
                    self.stepsSection
                }

                if !self.exercise.tips.isEmpty {
                    self.tipsSection
                }

                if !self.exercise.references.isEmpty {
                    self.referencesSection
                }
                
                if !self.exercise.alias.isEmpty {
                    self.aliasSection
                }
            }
            .listStyle(.insetGrouped)
        }
        .sheet(item: $activeSheet) { type in
            self.sheetView(type: type)
        }
        .navigationTitle(Text(exercise.title))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Menu("Exercise", systemImage: "ellipsis") {
                    options
                }
                if exercise.isCustom {
                    Button("Edit") {
                        self.activeSheet = .editExercise
                    }
                }
            }
        }
    }
}

#if DEBUG
struct ExerciseDetailView_Previews : PreviewProvider {
    static var previews: some View {
        NavigationStack {
            ExerciseDetailView(exercise: ExerciseStore.shared.exercises.first(where: { $0.everkineticId == 99 })!)
                .mockEnvironment(weightUnit: .metric)
        }
    }
}
#endif
