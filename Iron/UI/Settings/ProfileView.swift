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
    
    private func prominent(_ title: String, action: @escaping () -> Void) -> some View {
        Section {
            prominentButton(title, action: action)
        }
    }
    
    private func prominentButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title.localized)
                .font(.headline)
                .foregroundStyle(.black) // the accent color is white
                .frame(maxWidth: .infinity)
                .padding(6)
        }
        .buttonStyle(.glassProminent)
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets())
    }
    
    private func emptyRow(_ text: String) -> some View {
        Text(text.localized)
            .foregroundColor(.secondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
    }
    
    @ViewBuilder
    private var weightPage: some View {
        prominent("Add Weight") { self.showWeightEditor = true }
        let weights = store.profile.weights.sorted { $0.date > $1.date }
        if weights.isEmpty {
            Section { emptyRow("Add your first weight to track your progress.") }
        } else {
            if weights.count > 1 {
                Section {
                    Chart(weights) { entry in
                        LineMark(x: .value("Date", entry.date), y: .value("Weight", WeightUnit.convert(weight: entry.weight, from: .metric, to: weightUnit)))
                            .interpolationMethod(.monotone)
                        PointMark(x: .value("Date", entry.date), y: .value("Weight", WeightUnit.convert(weight: entry.weight, from: .metric, to: weightUnit)))
                    }
                    .chartYScale(domain: .automatic(includesZero: false))
                    .foregroundStyle(Color.accentColor)
                    .frame(height: 160)
                    .padding(.vertical, 8)
                }
            }
            Section {
                ForEach(weights) { entry in
                    HStack {
                        Text(entry.date.formatted(date: .abbreviated, time: .omitted))
                        Spacer()
                        Text(WeightUnit.format(weight: entry.weight, from: .metric, to: weightUnit))
                            .foregroundColor(.secondary)
                    }
                }
                .onDelete { offsets in
                    let ids = offsets.map { weights[$0].id }
                    self.store.profile.weights.removeAll { ids.contains($0.id) }
                }
            }
        }
    }
    
    @ViewBuilder
    private var measurementsPage: some View {
        prominent("Add Measurements") { self.showMeasurementEditor = true }
        let measurements = store.profile.measurements.sorted { $0.date > $1.date }
        if measurements.isEmpty {
            Section { emptyRow("Add your first measurement to track your progress.") }
        } else {
            ForEach(measurements) { measurement in
                Section(header: Text(measurement.date.formatted(date: .abbreviated, time: .omitted))) {
                    ForEach(Profile.Measurement.Part.allCases.filter { measurement.values[$0] != nil }, id: \.self) { part in
                        HStack {
                            Text(part.title.localized)
                            Spacer()
                            Text(Measurement(value: measurement.values[part] ?? 0, unit: UnitLength.centimeters).formatted(.measurement(width: .abbreviated, usage: .asProvided)))
                                .foregroundColor(.secondary)
                        }
                    }
                    Button("Delete", role: .destructive) {
                        self.store.profile.measurements.removeAll { $0.id == measurement.id }
                    }
                }
            }
        }
    }
    
    @ViewBuilder
    private var photosPage: some View {
        if store.profile.photos.isEmpty {
            Section {
                VStack(spacing: 10) {
                    Image(systemName: "photo.fill")
                        .font(.title2)
                        .foregroundColor(.secondary)
                        .frame(width: 48, height: 48)
                        .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    Text("No Progress Photos Yet")
                        .font(.title3.weight(.semibold))
                    Text("Add front and side photos to compare the changes over time. The photos are only stored on this device.")
                        .font(.footnote)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
            }
        } else {
            Section {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 8)], spacing: 8) {
                    ForEach(store.profile.photos) { photo in
                        VStack(spacing: 4) {
                            Color(.tertiarySystemFill)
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
                                .foregroundColor(.secondary)
                        }
                    }
                }
                .padding(.vertical, 4)
            }
        }
        PhotosPicker(selection: $photoItem, matching: .images) {
            Text("Add Progress Photo")
                .font(.headline)
                .foregroundStyle(.black) // the accent color is white
                .frame(maxWidth: .infinity)
                .padding(6)
        }
        .buttonStyle(.glassProminent)
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets())
    }
    
    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Section", selection: $page) {
                        Text("Weight").tag(Page.weight)
                        Text("Measurements").tag(Page.measurements)
                        Text("Photos").tag(Page.photos)
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }
                
                switch page {
                case .weight: weightPage
                case .measurements: measurementsPage
                case .photos: photosPage
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Profile")
            .toolbarTitleDisplayMode(.inlineLarge)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    NavigationLink(destination: PersonalDataView()) {
                        Label("Personal Data", systemImage: "pencil")
                    }
                    Button("Settings", systemImage: "gearshape") {
                        self.showSettings = true
                    }
                }
            }
            .sheet(isPresented: $showSettings) {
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
    
    var body: some View {
        Form {
            Section(header: Text("About You")) {
                HStack {
                    Text("Name").foregroundColor(.secondary)
                    TextField("Not Set", text: $store.profile.name)
                        .multilineTextAlignment(.trailing)
                }
                DatePicker(selection: birthDate, in: ...Date(), displayedComponents: .date) {
                    Text("Date of Birth").foregroundColor(.secondary)
                }
                Picker(selection: $store.profile.sex) {
                    Text("Not Set").tag(Profile.Sex?.none)
                    ForEach(Profile.Sex.allCases, id: \.self) { Text($0.title.localized).tag(Profile.Sex?.some($0)) }
                } label: {
                    Text("Sex").foregroundColor(.secondary)
                }
            }
            Section(header: Text("Body and Goals")) {
                HStack {
                    Text("Height").foregroundColor(.secondary)
                    TextField("Not Set", value: $store.profile.height, format: .number)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                    Text(MeasurementFormatter().string(from: UnitLength.centimeters)).foregroundColor(.secondary)
                }
                Picker(selection: $store.profile.goal) {
                    Text("Not Set").tag(Profile.Goal?.none)
                    ForEach(Profile.Goal.allCases, id: \.self) { Text($0.title.localized).tag(Profile.Goal?.some($0)) }
                } label: {
                    Text("Goal").foregroundColor(.secondary)
                }
                HStack {
                    Text("Target Weight").foregroundColor(.secondary)
                    TextField("Not Set", value: targetWeight, format: .number)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                    Text(MeasurementFormatter().string(from: settingsStore.weightUnit.unit)).foregroundColor(.secondary)
                }
                HStack {
                    Text("Health Limitations").foregroundColor(.secondary)
                    TextField("None", text: $store.profile.limitations)
                        .multilineTextAlignment(.trailing)
                }
            }
        }
        .scrollDismissesKeyboard(.immediately)
        .navigationTitle("Personal Data")
        .navigationBarTitleDisplayMode(.inline)
    }
}
