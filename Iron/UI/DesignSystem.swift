//
//  DesignSystem.swift
//  Iron
//
//  Colors and building blocks of the app's design.
//

import SwiftUI
import WorkoutDataKit

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

enum DS {
    static let bg = Color(hex: 0x1B1B1D)
    static let card = Color(hex: 0x29292C)
    static let chip = Color(hex: 0x38383B)
    static let ink = Color.white
    static let sub = Color(hex: 0x9B9BA1)
    static let faint = Color(hex: 0x5C5C61)
    static let line = Color(hex: 0x3A3A3D)
    static let accent = Color.white
    static let onAccent = Color(hex: 0x1C1C1E)
    static let accentTint = Color(hex: 0x48484C)
    static let green = Color(hex: 0x34C77B)
    static let greenTint = Color(hex: 0x1E3D30)
    static let red = Color(hex: 0xFF3B5C)
    static let redTint = Color(hex: 0x47222A)
    static let orange = Color(hex: 0xFF9F0A)
    
    static let screenPadding: CGFloat = 16
    static let cardRadius: CGFloat = 24
}

// MARK: - Containers

extension View {
    /// A card of the design: 24pt corners on the card color.
    func dsCard(padding: EdgeInsets = EdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16), radius: CGFloat = DS.cardRadius) -> some View {
        self
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(DS.card, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
    
    /// Full screen background and hidden system navigation bar, the screens draw their own.
    func dsScreen() -> some View {
        self
            .background(DS.bg.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
    }
    
    /// Keeps the content of a scroll view without a navigation bar from showing through the status bar.
    func dsStatusBarCover() -> some View {
        self.overlay(alignment: .top) {
            DS.bg.ignoresSafeArea(edges: .top).frame(height: 0)
        }
    }
    
    /// The notice the exercise media has to be shown with, below the bottom button.
    func dsAttribution() -> some View {
        self.overlay(alignment: .bottom) {
            // nothing scrolls through the area below the bottom button
            DS.bg.ignoresSafeArea(edges: .bottom).frame(height: 0)
        }
        .overlay {
            VStack {
                Spacer()
                Text(verbatim: ExerciseMedia.attribution)
                    .font(.system(size: 8))
                    .foregroundColor(DS.faint)
                    .padding(.bottom, 8)
            }
            .ignoresSafeArea(edges: .bottom)
            .allowsHitTesting(false)
        }
    }
    
    /// Rows of a `List` that draw their own background.
    func dsListRow(top: CGFloat = 0, bottom: CGFloat = 8) -> some View {
        self
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: top, leading: DS.screenPadding, bottom: bottom, trailing: DS.screenPadding))
    }
}

// MARK: - Controls

/// The 44pt round glass button of the navigation bars.
struct DSCircleButton: View {
    let systemImage: String
    var prominent = false
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            DSCircleLabel(systemImage: systemImage, prominent: prominent)
        }
        .buttonStyle(.plain)
    }
}

struct DSCircleLabel: View {
    let systemImage: String
    var prominent = false
    
    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: 17, weight: .medium))
            .foregroundColor(prominent ? DS.onAccent : DS.ink)
            .frame(width: 44, height: 44)
            .background(prominent ? DS.accent : DS.card, in: Circle())
            .glassEffect(prominent ? .regular.tint(DS.accent) : .regular, in: .circle)
            .contentShape(Circle())
    }
}

/// The custom navigation bar: leading button, centered title, trailing content.
struct DSNavBar<Leading: View, Trailing: View>: View {
    let title: String
    @ViewBuilder var leading: Leading
    @ViewBuilder var trailing: Trailing
    
    var body: some View {
        ZStack {
            Text(title)
                .font(.headline)
                .foregroundColor(DS.ink)
                .lineLimit(1)
                .padding(.horizontal, 60)
            HStack {
                leading
                Spacer()
                trailing
            }
        }
        .padding(.horizontal, DS.screenPadding)
        .frame(height: 52)
    }
}

/// The white capsule button at the bottom of the screens.
struct DSPrimaryButton: View {
    let title: String
    var systemImage: String? = nil
    var isEnabled = true
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let systemImage = systemImage {
                    Image(systemName: systemImage).font(.system(size: 15, weight: .semibold))
                }
                Text(title).font(.system(size: 17, weight: .medium))
            }
            .foregroundColor(isEnabled ? DS.onAccent : DS.faint)
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background(isEnabled ? DS.accent : DS.chip, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
    }
}

struct DSChip: View {
    let text: String
    var font: Font = .subheadline
    var foreground: Color = DS.ink
    var background: Color = DS.chip
    
    var body: some View {
        Text(text)
            .font(font.monospacedDigit())
            .foregroundColor(foreground)
            .lineLimit(1)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(background, in: Capsule())
    }
}

/// A 32pt circle with a symbol or text.
struct DSDot<Content: View>: View {
    var size: CGFloat = 32
    var background: Color = DS.chip
    @ViewBuilder var content: Content
    
    var body: some View {
        content
            .frame(width: size, height: size)
            .background(background, in: Circle())
    }
}

/// The capsule segmented control of the design.
struct DSSegmented<Value: Hashable>: View {
    let items: [(value: Value, title: String)]
    @Binding var selection: Value
    
    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                Button {
                    withAnimation(.snappy(duration: 0.2)) { selection = item.value }
                } label: {
                    Text(item.title)
                        .font(selection == item.value ? .footnote.weight(.semibold) : .footnote)
                        .foregroundColor(DS.ink)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity)
                        .frame(height: 28)
                        .background(selection == item.value ? DS.accentTint : Color.clear, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2)
        .background(DS.card, in: Capsule())
    }
}

/// Minus, value, plus.
struct DSStepper: View {
    let text: String
    let onDecrement: () -> Void
    let onIncrement: () -> Void
    
    var body: some View {
        HStack(spacing: 12) {
            Button(action: onDecrement) { Image(systemName: "minus").frame(width: 24, height: 28).contentShape(Rectangle()) }
            Text(text).font(.subheadline.weight(.semibold).monospacedDigit()).frame(minWidth: 36)
            Button(action: onIncrement) { Image(systemName: "plus").frame(width: 24, height: 28).contentShape(Rectangle()) }
        }
        .font(.footnote.weight(.semibold))
        .foregroundColor(DS.ink)
        .buttonStyle(.plain)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(DS.chip, in: Capsule())
    }
}

/// A row of a settings card: title, optional subtitle and trailing content.
struct DSRow<Trailing: View>: View {
    let title: String
    var subtitle: String? = nil
    var titleColor: Color = DS.ink
    var titleFont: Font = .callout.weight(.semibold)
    @ViewBuilder var trailing: Trailing
    
    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(titleFont).foregroundColor(titleColor)
                if let subtitle = subtitle {
                    Text(subtitle).font(.caption).foregroundColor(DS.sub)
                }
            }
            Spacer(minLength: 0)
            trailing
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .frame(minHeight: 58)
        .contentShape(Rectangle())
    }
}

/// Rows separated by hairlines on a card, with an optional headline above.
struct DSSection<Content: View>: View {
    var title: String? = nil
    @ViewBuilder var content: Content
    
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title = title {
                Text(title).font(.headline).foregroundColor(DS.ink).padding(.leading, 2)
            }
            _VariadicView.Tree(DSSectionLayout()) { content }
                .background(DS.card, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        }
    }
}

private struct DSSectionLayout: _VariadicView_MultiViewRoot {
    func body(children: _VariadicView.Children) -> some View {
        VStack(spacing: 0) {
            ForEach(children) { child in
                if child.id != children.first?.id {
                    DSDivider()
                }
                child
            }
        }
    }
}

struct DSChevron: View {
    var body: some View {
        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundColor(DS.faint)
    }
}

struct DSDivider: View {
    var body: some View {
        DS.line.frame(height: 0.5)
    }
}

// MARK: - Content

/// Three values in a row with small uppercase labels above.
struct DSStats: View {
    let items: [(title: String, value: String)]
    
    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                if index > 0 {
                    DS.line.frame(width: 0.5, height: 28)
                }
                VStack(spacing: 6) {
                    Text(item.title.localized.uppercased())
                        .font(.caption)
                        .foregroundColor(DS.sub)
                    Text(item.value)
                        .font(.headline.monospacedDigit())
                        .foregroundColor(DS.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
    }
}

/// Thumbnail, title and a caption, the row that represents an exercise everywhere.
struct DSExerciseRow<Trailing: View>: View {
    let exercise: Exercise?
    var title: String? = nil
    let subtitle: String
    @ViewBuilder var trailing: Trailing
    
    var body: some View {
        HStack(spacing: 12) {
            ExerciseThumbnail(exercise: exercise)
            VStack(alignment: .leading, spacing: 2) {
                Text(title ?? exercise?.title ?? "Unknown Exercise".localized)
                    .font(.headline)
                    .foregroundColor(DS.ink)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.caption)
                    .foregroundColor(DS.sub)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            trailing
        }
    }
}

/// Counted nouns, with the Russian plural forms.
enum Plural {
    private static func form(_ n: Int, _ one: String, _ few: String, _ many: String, _ english: String) -> String {
        guard Bundle.main.preferredLocalizations.first == "ru" else { return "\(n) " + (n == 1 ? english : english + "s") }
        let n10 = n % 10, n100 = n % 100
        if n10 == 1 && n100 != 11 { return "\(n) " + one }
        if (2...4).contains(n10) && !(12...14).contains(n100) { return "\(n) " + few }
        return "\(n) " + many
    }
    
    static func exercises(_ n: Int) -> String { form(n, "упражнение", "упражнения", "упражнений", "exercise") }
    static func sets(_ n: Int) -> String { form(n, "подход", "подхода", "подходов", "set") }
    static func workouts(_ n: Int) -> String { form(n, "тренировка", "тренировки", "тренировок", "workout") }
    static func years(_ n: Int) -> String { form(n, "год", "года", "лет", "year") }
    /// "5 подх."
    static func setsShort(_ n: Int) -> String { Bundle.main.preferredLocalizations.first == "ru" ? "\(n) подх." : sets(n) }
}

/// The calendar of the user with the first day of the week from the settings.
enum AppCalendar {
    static let firstWeekdayKey = "firstWeekday"
    
    static var current: Calendar {
        var calendar = Calendar.current
        let firstWeekday = UserDefaults.standard.integer(forKey: firstWeekdayKey) // 0 = the system setting
        if (1...7).contains(firstWeekday) { calendar.firstWeekday = firstWeekday }
        return calendar
    }
}

/// The rest timer settings that are not part of the `SettingsStore`.
enum RestSettings {
    static let autoStartKey = "autoStartRestTimer"
    static let betweenExercisesKey = "restBetweenExercises"
    static let defaultBetweenExercises: TimeInterval = 180
    
    static var autoStart: Bool {
        UserDefaults.standard.object(forKey: autoStartKey) as? Bool ?? true
    }
    
    static var betweenExercises: TimeInterval {
        UserDefaults.standard.object(forKey: betweenExercisesKey) as? TimeInterval ?? defaultBetweenExercises
    }
}

/// Rough estimates the designs show next to the real numbers.
enum WorkoutEstimate {
    /// kcal burned by strength training (MET 5)
    static func kcal(duration: TimeInterval) -> Int {
        let weight = ProfileStore.shared.profile.weights.sorted { $0.date > $1.date }.first?.weight ?? 75
        return Int((5 * weight * duration / 3600).rounded())
    }
    
    /// 2.5 minutes for every set
    static func duration(sets: Int) -> TimeInterval {
        Double(sets) * 150
    }
    
    static func durationString(_ duration: TimeInterval) -> String {
        let formatter = DateComponentsFormatter()
        formatter.unitsStyle = .abbreviated
        formatter.allowedUnits = duration >= 3600 ? [.hour, .minute] : [.minute]
        return formatter.string(from: max(duration, 60)) ?? ""
    }
}
