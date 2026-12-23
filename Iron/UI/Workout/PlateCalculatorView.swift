//
//  PlateCalculatorView.swift
//  Iron
//

import SwiftUI
import WorkoutDataKit

struct PlateCalculation: Equatable {
    /// the plates for one side of the bar, heaviest first
    let platesPerSide: [Double]
    /// the part of the total weight that cannot be loaded with the available plates
    let remainder: Double

    static func calculate(totalWeight: Double, barWeight: Double, availablePlates: [Double]) -> PlateCalculation? {
        guard totalWeight >= barWeight else { return nil }
        let epsilon = 0.0001
        var perSide = (totalWeight - barWeight) / 2
        var plates = [Double]()
        for plate in availablePlates.sorted(by: >) {
            while perSide + epsilon >= plate {
                plates.append(plate)
                perSide -= plate
            }
        }
        return PlateCalculation(platesPerSide: plates, remainder: max(perSide * 2, 0) < epsilon ? 0 : perSide * 2)
    }
}

extension WeightUnit {
    var availablePlates: [Double] {
        switch self {
        case .metric:
            return [25, 20, 15, 10, 5, 2.5, 1.25]
        case .imperial:
            return [45, 35, 25, 10, 5, 2.5]
        }
    }

    var availableBarWeights: [Double] {
        switch self {
        case .metric:
            return [20, 15, 10, 7.5]
        case .imperial:
            return [45, 35, 25, 15]
        }
    }
}

struct PlateCalculatorView: View {
    @EnvironmentObject var settingsStore: SettingsStore

    /// in the unit of the settings
    let totalWeight: Double

    @AppStorage("plateCalculatorBarWeightMetric") private var barWeightMetric = WeightUnit.metric.barbellWeight
    @AppStorage("plateCalculatorBarWeightImperial") private var barWeightImperial = WeightUnit.imperial.barbellWeight

    private var weightUnit: WeightUnit { settingsStore.weightUnit }

    private var barWeight: Binding<Double> {
        weightUnit == .metric ? $barWeightMetric : $barWeightImperial
    }

    private var calculation: PlateCalculation? {
        PlateCalculation.calculate(totalWeight: totalWeight, barWeight: barWeight.wrappedValue, availablePlates: weightUnit.availablePlates)
    }

    private func format(weight: Double) -> String {
        let formatter = MeasurementFormatter()
        formatter.unitOptions = .providedUnit
        formatter.numberFormatter.maximumFractionDigits = 2
        return formatter.string(from: Measurement(value: weight, unit: weightUnit.unit))
    }

    private func format(plate: Double) -> String {
        let formatter = NumberFormatter()
        formatter.maximumFractionDigits = 2
        return formatter.string(from: plate as NSNumber) ?? "\(plate)"
    }

    private func color(plate: Double) -> Color {
        let colors: [Color] = [.red, .blue, .yellow, .green, .gray, .orange, .purple]
        let index = weightUnit.availablePlates.firstIndex(of: plate) ?? 0
        return colors[index % colors.count]
    }

    private func height(plate: Double) -> CGFloat {
        let heaviest = weightUnit.availablePlates.max() ?? plate
        return 44 + 66 * CGFloat(plate / heaviest)
    }

    private func barbell(plates: [Double]) -> some View {
        HStack(spacing: 2) {
            Capsule()
                .fill(Color(.systemGray3))
                .frame(width: 48, height: 10)
            RoundedRectangle(cornerRadius: 2)
                .fill(Color(.systemGray2))
                .frame(width: 8, height: 30)
            ForEach(Array(plates.enumerated()), id: \.offset) { _, plate in
                RoundedRectangle(cornerRadius: 4)
                    .fill(color(plate: plate).gradient)
                    .frame(width: 16, height: height(plate: plate))
            }
            Capsule()
                .fill(Color(.systemGray3))
                .frame(width: 32, height: 14)
        }
        .frame(maxWidth: .infinity, minHeight: 116)
        .accessibilityHidden(true)
    }

    private func groupedPlates(_ plates: [Double]) -> [(plate: Double, count: Int)] {
        var groups = [(plate: Double, count: Int)]()
        for plate in plates {
            if let last = groups.last, last.plate == plate {
                groups[groups.count - 1].count += 1
            } else {
                groups.append((plate, 1))
            }
        }
        return groups
    }

    var body: some View {
        List {
            if let calculation = calculation {
                Section {
                    barbell(plates: calculation.platesPerSide)
                }

                Section(header: Text("Per Side"), footer: calculation.remainder > 0 ? Text("\(format(weight: calculation.remainder)) can't be loaded with the available plates.") : nil) {
                    if calculation.platesPerSide.isEmpty {
                        Text("No plates needed").foregroundColor(.secondary)
                    }
                    ForEach(groupedPlates(calculation.platesPerSide), id: \.plate) { group in
                        HStack {
                            Image(systemName: "circle.fill")
                                .imageScale(.small)
                                .foregroundColor(color(plate: group.plate))
                            Text(format(weight: group.plate))
                            Spacer()
                            Text("× \(group.count)")
                                .font(Font.body.monospacedDigit())
                                .foregroundColor(.secondary)
                        }
                    }
                }
            } else {
                Section {
                    Text("The weight is lower than the weight of the bar.").foregroundColor(.secondary)
                }
            }

            Section {
                Picker("Bar", selection: barWeight) {
                    ForEach(weightUnit.availableBarWeights, id: \.self) { weight in
                        Text(format(weight: weight)).tag(weight)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(Text(format(weight: totalWeight)))
        .navigationSubtitle("Plate Calculator")
        .navigationBarTitleDisplayMode(.inline)
    }
}

#if DEBUG
struct PlateCalculatorView_Previews: PreviewProvider {
    static var previews: some View {
        NavigationStack {
            PlateCalculatorView(totalWeight: 92.5)
        }
        .mockEnvironment(weightUnit: .metric)
    }
}
#endif
