//
//  ProfileView.swift
//  Iron
//

import SwiftUI
import Charts
import PhotosUI
import WorkoutDataKit

// MARK: - Data

struct Profile: Codable {
    enum Sex: String, Codable, CaseIterable {
        case male, female
        var title: String { self == .male ? "Male" : "Female" }
    }
    
    enum Goal: String, Codable, CaseIterable {
        case strength, muscle, composition, weightLoss
        var title: String {
            switch self {
            case .strength: return "Get Stronger"
            case .muscle: return "Build Muscle"
            case .composition: return "Improve Body Composition"
            case .weightLoss: return "Lose Weight"
            }
        }
    }
    
    enum Experience: String, Codable, CaseIterable {
        case beginner, intermediate, advanced
        var title: String {
            switch self {
            case .beginner: return "Beginner"
            case .intermediate: return "Intermediate"
            case .advanced: return "Advanced"
            }
        }
    }
    
    enum Place: String, Codable, CaseIterable {
        case gym, home
        var title: String { self == .gym ? "Gym" : "At Home" }
        var shortTitle: String { self == .gym ? "Gym Floor" : "At Home" }
    }
    
    struct WeightEntry: Codable, Identifiable {
        var id = UUID()
        var date: Date
        var weight: Double // kg
    }
    
    struct Measurement: Codable, Identifiable {
        enum Part: String, Codable, CaseIterable {
            case chest, waist, hips, arm, thigh
            var title: String {
                switch self {
                case .chest: return "Chest"
                case .waist: return "Waist"
                case .hips: return "Hips"
                case .arm: return "Arm"
                case .thigh: return "Thigh"
                }
            }
        }
        
        var id = UUID()
        var date: Date
        var values: [Part: Double] // cm
    }
    
    struct Photo: Codable, Identifiable {
        var id = UUID()
        var date: Date
    }
    
    var name = ""
    var birthDate: Date?
    var sex: Sex?
    var height: Double? // cm
    var goal: Goal?
    var targetWeight: Double? // kg
    var experience: Experience?
    var place: Place?
    var limitations = ""
    var weights = [WeightEntry]()
    var measurements = [Measurement]()
    var photos = [Photo]()
}

final class ProfileStore: ObservableObject {
    static let shared = ProfileStore()
    
    @Published var profile: Profile {
        didSet { save() }
    }
    
    private let directory: URL
    private var fileURL: URL { directory.appendingPathComponent("profile.json") }
    
    private init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        directory = base.appendingPathComponent("Profile", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        if let data = try? Data(contentsOf: directory.appendingPathComponent("profile.json")), let profile = try? JSONDecoder().decode(Profile.self, from: data) {
            self.profile = profile
        } else {
            self.profile = Profile()
        }
    }
    
    private func save() {
        guard let data = try? JSONEncoder().encode(profile) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
    
    func photoURL(for photo: Profile.Photo) -> URL {
        directory.appendingPathComponent("photo-\(photo.id.uuidString).jpg")
    }
    
    func addPhoto(_ image: UIImage) {
        guard let data = image.jpegData(compressionQuality: 0.85) else { return }
        let photo = Profile.Photo(date: Date())
        do { try data.write(to: photoURL(for: photo), options: .atomic) } catch { return }
        profile.photos.insert(photo, at: 0)
    }
    
    func delete(photo: Profile.Photo) {
        try? FileManager.default.removeItem(at: photoURL(for: photo))
        profile.photos.removeAll { $0.id == photo.id }
    }
}

// MARK: - Profile

struct ProfileView: View {
    @EnvironmentObject var settingsStore: SettingsStore
    @ObservedObject private var store = ProfileStore.shared
    
    private enum Page: Int {
        case weight, measurements, photos
    }
    
    @State private var page = Page.weight
    @State private var showSettings = false
    @State private var showWeightEditor = false
    @State private var showMeasurementEditor = false
    @State private var photoItem: PhotosPickerItem?
    
    private var weightUnit: WeightUnit { settingsStore.weightUnit }
    
    /// body weight with at most one fraction digit, the entries can come from the other unit
    private func format(weight: Double) -> String {
        let formatter = weightUnit.formatter
        formatter.numberFormatter.maximumFractionDigits = 1
        return formatter.string(from: Measurement(value: weight, unit: UnitMass.kilograms).converted(to: weightUnit.unit))
    }
    
    private func emptyCard(_ text: String) -> some View {
        Text(text.localized)
            .font(.callout)
            .foregroundColor(DS.sub)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .dsCard(padding: EdgeInsets(top: 14, leading: 20, bottom: 14, trailing: 20))
    }
    
    @ViewBuilder
    private var weightPage: some View {
        DSPrimaryButton(title: "Add Weight".localized) { self.showWeightEditor = true }
        let weights = store.profile.weights.sorted { $0.date > $1.date }
        if weights.isEmpty {
            emptyCard("Add your first weight to track your progress.")
        } else {
            if weights.count > 1 {
                Chart(weights) { entry in
                    LineMark(x: .value("Date", entry.date), y: .value("Weight", WeightUnit.convert(weight: entry.weight, from: .metric, to: weightUnit)))
                        .interpolationMethod(.monotone)
                    PointMark(x: .value("Date", entry.date), y: .value("Weight", WeightUnit.convert(weight: entry.weight, from: .metric, to: weightUnit)))
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .foregroundStyle(DS.accent)
                .frame(height: 160)
                .dsCard()
            }
            DSSection {
                ForEach(weights) { entry in
                    DSRow(title: entry.date.formatted(date: .abbreviated, time: .omitted), titleFont: .callout) {
                        Text(format(weight: entry.weight)).font(.callout).foregroundColor(DS.sub)
                    }
                    .contextMenu {
                        Button("Delete", systemImage: "trash", role: .destructive) {
                            self.store.profile.weights.removeAll { $0.id == entry.id }
                        }
                    }
                }
            }
        }
    }
    
    @ViewBuilder
    private var measurementsPage: some View {
        DSPrimaryButton(title: "Add Measurements".localized) { self.showMeasurementEditor = true }
        let measurements = store.profile.measurements.sorted { $0.date > $1.date }
        if measurements.isEmpty {
            emptyCard("Add your first measurement to track your progress.")
        } else {
            ForEach(measurements) { measurement in
                DSSection(title: measurement.date.formatted(date: .abbreviated, time: .omitted)) {
                    ForEach(Profile.Measurement.Part.allCases.filter { measurement.values[$0] != nil }, id: \.self) { part in
                        DSRow(title: part.title.localized, titleFont: .callout) {
                            Text(Measurement(value: measurement.values[part] ?? 0, unit: UnitLength.centimeters).formatted(.measurement(width: .abbreviated, usage: .asProvided))).font(.callout).foregroundColor(DS.sub)
                        }
                    }
                }
                .contextMenu {
                    Button("Delete", systemImage: "trash", role: .destructive) {
                        self.store.profile.measurements.removeAll { $0.id == measurement.id }
                    }
                }
            }
        }
    }
    
    private var photoPicker: some View {
        PhotosPicker(selection: $photoItem, matching: .images) {
            Text("Add Progress Photo")
                .font(.system(size: 17, weight: .medium))
                .foregroundColor(DS.onAccent)
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .background(DS.accent, in: Capsule())
        }
        .buttonStyle(.plain)
    }
    
    @ViewBuilder
    private var photosPage: some View {
        if store.profile.photos.isEmpty {
            VStack(spacing: 10) {
                Image(systemName: "photo.fill")
                    .font(.title2)
                    .foregroundColor(DS.sub)
                    .frame(width: 48, height: 48)
                    .background(DS.chip, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                Text("No Progress Photos Yet")
                    .font(.title3.weight(.semibold))
                    .foregroundColor(DS.ink)
                    .padding(.top, 2)
                Text("Add front and side photos to compare the changes over time. The photos are only stored on this device.")
                    .font(.footnote)
                    .foregroundColor(DS.sub)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
                photoPicker.padding(.top, 6)
            }
            .frame(maxWidth: .infinity)
            .dsCard(padding: EdgeInsets(top: 24, leading: 18, bottom: 18, trailing: 18), radius: 28)
        } else {
            photoPicker
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 8)], spacing: 8) {
                ForEach(store.profile.photos) { photo in
                    VStack(spacing: 4) {
                        DS.chip
                            .aspectRatio(3 / 4, contentMode: .fit)
                            .overlay {
                                if let image = UIImage(contentsOfFile: store.photoURL(for: photo).path) {
                                    Image(uiImage: image).resizable().scaledToFill()
                                }
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .contextMenu {
                                Button("Delete", systemImage: "trash", role: .destructive) {
                                    self.store.delete(photo: photo)
                                }
                            }
                        Text(photo.date.formatted(date: .abbreviated, time: .omitted))
                            .font(.caption2)
                            .foregroundColor(DS.sub)
                    }
                }
            }
            .dsCard()
        }
    }
    
    @State private var showPersonalData = false
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    HStack(spacing: 5) {
                        Text("Profile").font(.largeTitle.bold()).foregroundColor(DS.ink)
                        Spacer()
                        DSCircleButton(systemImage: "pencil") { self.showPersonalData = true }
                        DSCircleButton(systemImage: "gearshape") { self.showSettings = true }
                    }
                    .padding(.top, 8)
                    .padding(.bottom, 8)
                    
                    DSSegmented(items: [(Page.weight, "Weight".localized), (Page.measurements, "Measurements".localized), (Page.photos, "Photos".localized)], selection: $page)
                    
                    switch page {
                    case .weight: weightPage
                    case .measurements: measurementsPage
                    case .photos: photosPage
                    }
                }
                .padding(.horizontal, DS.screenPadding)
                .padding(.bottom, 40)
            }
            .dsStatusBarCover()
            .dsScreen()
            .navigationDestination(isPresented: $showPersonalData) {
                PersonalDataView()
            }
            .fullScreenCover(isPresented: $showSettings) {
                SettingsView()
                    .environmentObject(settingsStore)
            }
            .sheet(isPresented: $showWeightEditor) {
                WeightEntrySheet()
                    .environmentObject(settingsStore)
                    .presentationDetents([.medium])
            }
            .sheet(isPresented: $showMeasurementEditor) {
                MeasurementSheet()
                    .presentationDetents([.medium, .large])
            }
            .onChange(of: photoItem) {
                guard let item = photoItem else { return }
                self.photoItem = nil
                Task {
                    guard let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) else { return }
                    await MainActor.run { self.store.addPhoto(image) }
                }
            }
        }
    }
}

// MARK: - Sheets

private struct WeightEntrySheet: View {
    @EnvironmentObject var settingsStore: SettingsStore
    @Environment(\.dismiss) private var dismiss
    
    @State private var date = Date()
    @State private var weight: Double?
    
    var body: some View {
        NavigationStack {
            Form {
                DatePicker("Date", selection: $date, in: ...Date(), displayedComponents: .date)
                HStack {
                    Text("Weight")
                    TextField("Weight", value: $weight, format: .number)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                    Text(MeasurementFormatter().string(from: settingsStore.weightUnit.unit))
                        .foregroundColor(.secondary)
                }
            }
            .navigationTitle("Add Weight")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { self.dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if let weight = weight, weight > 0 {
                            ProfileStore.shared.profile.weights.append(.init(date: date, weight: WeightUnit.convert(weight: weight, from: settingsStore.weightUnit, to: .metric)))
                        }
                        self.dismiss()
                    }
                    .disabled((weight ?? 0) <= 0)
                }
            }
        }
    }
}

private struct MeasurementSheet: View {
    @Environment(\.dismiss) private var dismiss
    
    @State private var date = Date()
    @State private var values = [Profile.Measurement.Part: Double]()
    
    private func binding(_ part: Profile.Measurement.Part) -> Binding<Double?> {
        Binding(get: { self.values[part] }, set: { self.values[part] = $0 })
    }
    
    var body: some View {
        NavigationStack {
            Form {
                DatePicker("Date", selection: $date, in: ...Date(), displayedComponents: .date)
                Section {
                    ForEach(Profile.Measurement.Part.allCases, id: \.self) { part in
                        HStack {
                            Text(part.title.localized)
                            TextField("—", value: binding(part), format: .number)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                            Text(MeasurementFormatter().string(from: UnitLength.centimeters))
                                .foregroundColor(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("Add Measurements")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { self.dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let values = self.values.filter { $0.value > 0 }
                        if !values.isEmpty {
                            ProfileStore.shared.profile.measurements.append(.init(date: date, values: values))
                        }
                        self.dismiss()
                    }
                    .disabled(values.filter { $0.value > 0 }.isEmpty)
                }
            }
        }
    }
}

// MARK: - Personal Data

struct PersonalDataView: View {
    @EnvironmentObject var settingsStore: SettingsStore
    @ObservedObject private var store = ProfileStore.shared
    
    private var birthDate: Binding<Date> {
        Binding(get: { self.store.profile.birthDate ?? Calendar.current.date(byAdding: .year, value: -25, to: Date())! }, set: { self.store.profile.birthDate = $0 })
    }
    
    private var targetWeight: Binding<Double?> {
        Binding(
            get: { self.store.profile.targetWeight.map { WeightUnit.convert(weight: $0, from: .metric, to: self.settingsStore.weightUnit) } },
            set: { self.store.profile.targetWeight = $0.map { WeightUnit.convert(weight: $0, from: self.settingsStore.weightUnit, to: .metric) } }
        )
    }
    
    @Environment(\.dismiss) private var dismiss
    @State private var showBirthDate = false
    
    private func label(_ text: String) -> Text {
        Text(text.localized).font(.subheadline).foregroundColor(DS.sub)
    }
    
    private func fieldLabel(_ text: String) -> some View {
        label(text).lineLimit(1).fixedSize()
    }
    
    private func field<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 8) {
            fieldLabel(title)
            Spacer(minLength: 8)
            content()
            DSChevron()
        }
        .font(.callout)
        .foregroundColor(DS.ink)
        .padding(.horizontal, 16)
        .frame(height: 58)
    }
    
    var body: some View {
        VStack(spacing: 0) {
            DSNavBar(title: "Personal Data".localized) {
                DSCircleButton(systemImage: "chevron.left") { self.dismiss() }
            } trailing: { EmptyView() }
            
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    DSSection(title: "About You".localized) {
                        field("Name") {
                            TextField("Not Set".localized, text: $store.profile.name).multilineTextAlignment(.trailing)
                        }
                        Button { self.showBirthDate = true } label: {
                            field("Date of Birth") {
                                Text(store.profile.birthDate?.formatted(date: .long, time: .omitted) ?? "Not Set".localized)
                            }
                        }
                        .buttonStyle(.plain)
                        Menu {
                            ForEach(Profile.Sex.allCases, id: \.self) { sex in
                                Button(sex.title.localized) { self.store.profile.sex = sex }
                            }
                        } label: {
                            field("Sex") { Text(store.profile.sex?.title.localized ?? "Not Set".localized) }
                        }
                        .buttonStyle(.plain)
                    }
                    DSSection(title: "Body and Goals".localized) {
                        field("Height") {
                            TextField("Not Set".localized, value: $store.profile.height, format: .number.precision(.fractionLength(0...1))).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                            Text(MeasurementFormatter().string(from: UnitLength.centimeters))
                        }
                        Menu {
                            ForEach(Profile.Goal.allCases, id: \.self) { goal in
                                Button(goal.title.localized) { self.store.profile.goal = goal }
                            }
                        } label: {
                            field("Goal") { Text(store.profile.goal?.title.localized ?? "Not Set".localized) }
                        }
                        .buttonStyle(.plain)
                        field("Target Weight") {
                            TextField("Not Set".localized, value: targetWeight, format: .number.precision(.fractionLength(0...1))).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                            Text(MeasurementFormatter().string(from: settingsStore.weightUnit.unit))
                        }
                        field("Health Limitations") {
                            TextField("None".localized, text: $store.profile.limitations).multilineTextAlignment(.trailing)
                        }
                    }
                }
                .padding(.horizontal, DS.screenPadding)
                .padding(.top, 26)
                .padding(.bottom, 90)
            }
            .scrollDismissesKeyboard(.immediately)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            DSPrimaryButton(title: "Save Changes".localized) { self.dismiss() }
                .padding(.horizontal, 20)
                .padding(.bottom, 8)
        }
        .dsScreen()
        .toolbar(.hidden, for: .tabBar)
        .sheet(isPresented: $showBirthDate) {
            DatePicker("Date of Birth", selection: birthDate, in: ...Date(), displayedComponents: .date)
                .datePickerStyle(.wheel)
                .labelsHidden()
                .presentationDetents([.height(260)])
                .presentationBackground(DS.card)
        }
    }
}
