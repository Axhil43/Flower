// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import SwiftUI

struct FlowbarToolsView: View {
    @ObservedObject private var dock = FlowbarSideDockController.shared

    var body: some View {
        VStack(spacing: 12) {
            FlowerSegments(
                options: FlowbarTool.allCases.map { (value: $0, label: $0.label) },
                selection: dock.selectedTool
            ) { dock.selectedTool = $0 }

            switch dock.selectedTool {
            case .calculator: FlowbarCalculatorView()
            case .convert: FlowbarConvertView()
            case .clock: FlowbarWorldClockView()
            case .light: FlowbarLightView()
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, FlowerStyle.pad)
        .padding(.bottom, 10)
    }
}

private struct FlowbarCalculatorView: View {
    @State private var expression = ""
    @FocusState private var focused: Bool

    private static let rows = [
        ["C", "(", ")", "÷"], ["7", "8", "9", "×"], ["4", "5", "6", "-"], ["1", "2", "3", "+"], ["⌫", "0", ".", "="]
    ]

    private var result: CommandBarCalculator.Result? { CommandBarCalculator.evaluate(expression) }
    /// Typed the way this Mac writes decimals, which the calculator expects.
    private var decimal: String { Locale.current.decimalSeparator ?? "." }

    var body: some View {
        VStack(spacing: 8) {
            VStack(alignment: .trailing, spacing: 4) {
                TextField("12 × 4, 15% of 80, sqrt(2)", text: $expression)
                    .textFieldStyle(.plain)
                    .multilineTextAlignment(.trailing)
                    .font(.system(size: 16))
                    .focused($focused)
                    .onSubmit(finish)
                Text(result?.formatted ?? " ")
                    .font(.system(size: 28, weight: .semibold).monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .textSelection(.enabled)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .flowerCard()

            ForEach(Self.rows, id: \.self) { row in
                HStack(spacing: 8) {
                    ForEach(row, id: \.self) { key in
                        Button { press(key) } label: {
                            Text(key == "." ? decimal : key)
                                .font(.system(size: 17, weight: .medium))
                                .frame(maxWidth: .infinity)
                                .frame(height: 44)
                                .background(key == "=" ? FlowerStyle.accent : FlowerStyle.fill,
                                            in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .foregroundStyle(key == "=" ? Color.white : Color.primary)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .onAppear { focused = true }
    }

    private func press(_ key: String) {
        FlowerHaptics.tap()
        switch key {
        case "C": expression = ""
        case "⌫": if !expression.isEmpty { expression.removeLast() }
        case "=": finish()
        case ".": expression += decimal
        default: expression += key
        }
    }

    private func finish() {
        if let reusable = result?.reusableExpression { expression = reusable }
    }
}

private struct FlowbarConvertView: View {
    private struct UnitGroup {
        let name: String
        let units: [(name: String, unit: Dimension)]
    }

    private static let groups: [UnitGroup] = [
        UnitGroup(name: "Length", units: [
            ("Kilometers", UnitLength.kilometers), ("Meters", UnitLength.meters), ("Centimeters", UnitLength.centimeters),
            ("Millimeters", UnitLength.millimeters), ("Miles", UnitLength.miles), ("Yards", UnitLength.yards),
            ("Feet", UnitLength.feet), ("Inches", UnitLength.inches)]),
        UnitGroup(name: "Weight", units: [
            ("Kilograms", UnitMass.kilograms), ("Grams", UnitMass.grams), ("Milligrams", UnitMass.milligrams),
            ("Pounds", UnitMass.pounds), ("Ounces", UnitMass.ounces)]),
        UnitGroup(name: "Heat", units: [
            ("Celsius", UnitTemperature.celsius), ("Fahrenheit", UnitTemperature.fahrenheit),
            ("Kelvin", UnitTemperature.kelvin)]),
        UnitGroup(name: "Volume", units: [
            ("Liters", UnitVolume.liters), ("Milliliters", UnitVolume.milliliters), ("US gallons", UnitVolume.gallons),
            ("US cups", UnitVolume.cups), ("US fluid ounces", UnitVolume.fluidOunces),
            ("US tablespoons", UnitVolume.tablespoons), ("US teaspoons", UnitVolume.teaspoons)]),
        UnitGroup(name: "Speed", units: [
            ("km/h", UnitSpeed.kilometersPerHour), ("mph", UnitSpeed.milesPerHour), ("m/s", UnitSpeed.metersPerSecond),
            ("Knots", UnitSpeed.knots)]),
        UnitGroup(name: "Data", units: [
            ("Megabytes", UnitInformationStorage.megabytes), ("Gigabytes", UnitInformationStorage.gigabytes),
            ("Terabytes", UnitInformationStorage.terabytes), ("Mebibytes", UnitInformationStorage.mebibytes),
            ("Gibibytes", UnitInformationStorage.gibibytes), ("Megabits", UnitInformationStorage.megabits)])
    ]

    @State private var group = 0
    @State private var from = 0
    @State private var to = 1
    @State private var amount = "1"

    private var units: [(name: String, unit: Dimension)] { Self.groups[group].units }

    private var answer: String {
        guard let value = try? Double(amount, format: FloatingPointFormatStyle<Double>()) else { return "–" }
        let base = units[from].unit.converter.baseUnitValue(fromValue: value)
        let converted = units[to].unit.converter.value(fromBaseUnitValue: base)
        return converted.formatted(.number.precision(.significantDigits(1...7)))
    }

    var body: some View {
        VStack(spacing: 10) {
            FlowerSegments(
                options: Self.groups.indices.map { (value: $0, label: Self.groups[$0].name) },
                selection: group
            ) {
                from = 0
                to = 1
                group = $0
            }
            HStack(spacing: 8) {
                TextField("Amount", text: $amount).flowerField()
                picker($from)
            }
            FlowerIconButton(symbol: "arrow.up.arrow.down", help: "Swap") {
                let previous = from
                from = to
                to = previous
            }
            HStack(spacing: 8) {
                Text(answer)
                    .font(.system(size: 22, weight: .semibold).monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                picker($to)
            }
        }
        .flowerCard()
    }

    private func picker(_ selection: Binding<Int>) -> some View {
        Picker("Unit", selection: selection) {
            ForEach(units.indices, id: \.self) { Text(units[$0].name).tag($0) }
        }
        .labelsHidden()
        .frame(width: 150)
    }
}

private struct FlowbarWorldClockView: View {
    @ObservedObject private var settings = FlowbarSettings.shared
    @State private var search = ""

    private var matches: [String] {
        let query = search.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: " ", with: "_")
        guard !query.isEmpty else { return [] }
        return Array(TimeZone.knownTimeZoneIdentifiers.filter {
            $0.localizedCaseInsensitiveContains(query) && !settings.worldClocks.contains($0)
        }.prefix(5))
    }

    var body: some View {
        VStack(spacing: 8) {
            TextField("Add a city, such as Tokyo", text: $search).flowerField()
            ForEach(matches, id: \.self) { zone in
                Button {
                    settings.worldClocks.append(zone)
                    search = ""
                } label: {
                    Label(city(zone), systemImage: "plus")
                        .font(.system(size: 12))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            ScrollView {
                TimelineView(.everyMinute) { context in
                    VStack(spacing: 8) {
                        ForEach(settings.worldClocks, id: \.self) { zone in
                            row(zone, now: context.date)
                        }
                    }
                }
            }
        }
    }

    private func row(_ identifier: String, now: Date) -> some View {
        let zone = TimeZone(identifier: identifier) ?? .current
        var time = Date.FormatStyle(date: .omitted, time: .shortened)
        time.timeZone = zone
        var day = Date.FormatStyle().weekday(.wide)
        day.timeZone = zone
        let hours = Double(zone.secondsFromGMT(for: now) - TimeZone.current.secondsFromGMT(for: now)) / 3600
        let offset = hours == 0 ? "same time" : "\(hours > 0 ? "+" : "")\(hours.formatted()) h"
        return HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(city(identifier))
                    .font(.system(size: 13, weight: .medium))
                Text("\(now.formatted(day)), \(offset)")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text(now.formatted(time))
                .font(.system(size: 20, weight: .semibold).monospacedDigit())
            FlowerIconButton(symbol: "minus.circle", help: "Remove \(city(identifier))") {
                settings.worldClocks.removeAll { $0 == identifier }
            }
        }
        .flowerCard()
    }

    private func city(_ identifier: String) -> String {
        (identifier.split(separator: "/").last.map(String.init) ?? identifier).replacingOccurrences(of: "_", with: " ")
    }
}

private struct FlowbarLightView: View {
    @ObservedObject private var light = FlowbarScreenLight.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("A soft light around the edge of your screen, for video calls. You can keep working underneath it.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            Button(light.isOn ? "Turn off" : "Turn on") {
                FlowerHaptics.tap()
                light.toggle()
            }
            .buttonStyle(.borderedProminent)
            slider("Brightness", value: $light.strength, range: 0.2...1)
            slider("Warmth", value: $light.warmth, range: 0...1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .flowerCard()
    }

    private func slider(_ title: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 11))
                .frame(width: 66, alignment: .leading)
            Slider(value: value, in: range)
                .controlSize(.small)
                .accessibilityLabel(title)
        }
    }
}
