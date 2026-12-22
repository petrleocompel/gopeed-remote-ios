import SwiftUI

/// Dynamic settings section rendered for a Gopeed extension's declared `ExtensionSetting` items.
struct ExtensionSettingsSection: View {
    let settings: [ExtensionSetting]
    @Binding var settingDrafts: [String: JSONValue]
    @Binding var numberTextDrafts: [String: String]
    let isSaving: Bool
    let onSave: () -> Void

    var body: some View {
        Section("Settings") {
            ForEach(settings) { setting in
                settingField(for: setting)
            }

            Button(action: onSave) {
                HStack {
                    Spacer()
                    if isSaving {
                        ProgressView()
                            .padding(.trailing, 6)
                    }
                    Text(isSaving ? "Saving Settings..." : "Save Settings")
                        .fontWeight(.semibold)
                    Spacer()
                }
            }
            .disabled(isSaving)
            .accessibilityIdentifier("saveExtensionSettingsButton")
        }
    }

    @ViewBuilder
    private func settingField(for setting: ExtensionSetting) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if let options = setting.options, !options.isEmpty {
                Picker(selection: optionBinding(for: setting, options: options)) {
                    ForEach(options, id: \.value) { option in
                        Text(option.label).tag(option.value)
                    }
                } label: {
                    settingTitleLabel(setting)
                }
            } else {
                switch setting.type {
                case .boolean:
                    Toggle(isOn: boolBinding(for: setting)) {
                        settingTitleLabel(setting)
                    }
                case .number:
                    settingTitleLabel(setting)
                    TextField("Enter number", text: numberTextBinding(for: setting))
                        .keyboardType(.decimalPad)
                        .textFieldStyle(.roundedBorder)
                case .string:
                    settingTitleLabel(setting)
                    if Self.isSensitiveSetting(setting) {
                        SecureField("Enter value", text: stringBinding(for: setting))
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .textFieldStyle(.roundedBorder)
                    } else {
                        TextField("Enter value", text: stringBinding(for: setting))
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .textFieldStyle(.roundedBorder)
                    }
                }
            }

            if let description = setting.description?.trimmingCharacters(in: .whitespacesAndNewlines),
               !description.isEmpty {
                Text(description)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }

    private func settingTitleLabel(_ setting: ExtensionSetting) -> some View {
        HStack(spacing: 4) {
            Text(setting.title.isEmpty ? setting.name : setting.title)
                .font(.subheadline.weight(.medium))
            if setting.required == true {
                Text("*")
                    .foregroundStyle(.red)
                    .accessibilityLabel("Required")
            }
        }
    }

    private func optionBinding(
        for setting: ExtensionSetting,
        options: [ExtensionSettingOption]
    ) -> Binding<JSONValue> {
        let fallback = options.first?.value ?? .null
        return Binding(
            get: {
                let current = settingDrafts[setting.name] ?? setting.value ?? fallback
                if options.contains(where: { $0.value == current }) {
                    return current
                }
                return fallback
            },
            set: { newValue in
                settingDrafts[setting.name] = newValue
            }
        )
    }

    private func boolBinding(for setting: ExtensionSetting) -> Binding<Bool> {
        Binding(
            get: { settingDrafts[setting.name]?.boolValue ?? setting.value?.boolValue ?? false },
            set: { newValue in settingDrafts[setting.name] = .bool(newValue) }
        )
    }

    private func stringBinding(for setting: ExtensionSetting) -> Binding<String> {
        Binding(
            get: { settingDrafts[setting.name]?.stringValue ?? setting.value?.stringValue ?? "" },
            set: { newValue in settingDrafts[setting.name] = .string(newValue) }
        )
    }

    private func numberTextBinding(for setting: ExtensionSetting) -> Binding<String> {
        Binding(
            get: { numberTextDrafts[setting.name] ?? Self.formatNumberDraft(setting.value ?? .null) },
            set: { newValue in numberTextDrafts[setting.name] = newValue }
        )
    }

    // MARK: - Helpers & Payload Validation

    static func isSensitiveSetting(_ setting: ExtensionSetting) -> Bool {
        let combined = "\(setting.name) \(setting.title)".lowercased()
        let keywords = ["password", "token", "secret", "key"]
        return keywords.contains { combined.contains($0) }
    }

    static func defaultValue(for setting: ExtensionSetting) -> JSONValue {
        if let firstOption = setting.options?.first {
            return firstOption.value
        }
        switch setting.type {
        case .boolean: return .bool(false)
        case .number: return .int(0)
        case .string: return .string("")
        }
    }

    static func formatNumberDraft(_ value: JSONValue) -> String {
        switch value {
        case let .int(intVal):
            return String(intVal)
        case let .double(doubleVal):
            if doubleVal.rounded() == doubleVal,
               doubleVal >= Double(Int.min),
               doubleVal <= Double(Int.max) {
                return String(Int(doubleVal))
            }
            return String(doubleVal)
        case let .string(strVal):
            return strVal
        default:
            return ""
        }
    }

    static func buildPayload(
        settings: [ExtensionSetting],
        settingDrafts: [String: JSONValue],
        numberTextDrafts: [String: String]
    ) -> Result<[String: JSONValue], SettingValidationError> {
        var payload: [String: JSONValue] = [:]
        for setting in settings {
            switch resolveSettingValue(setting, settingDrafts: settingDrafts, numberTextDrafts: numberTextDrafts) {
            case let .success(value):
                payload[setting.name] = value
            case let .failure(error):
                return .failure(error)
            }
        }
        return .success(payload)
    }

    private static func resolveSettingValue(
        _ setting: ExtensionSetting,
        settingDrafts: [String: JSONValue],
        numberTextDrafts: [String: String]
    ) -> Result<JSONValue, SettingValidationError> {
        if let options = setting.options, !options.isEmpty {
            let value = settingDrafts[setting.name] ?? setting.value ?? options.first?.value ?? .null
            return .success(value)
        }

        switch setting.type {
        case .boolean:
            return .success(.bool(settingDrafts[setting.name]?.boolValue ?? false))
        case .string:
            let text = settingDrafts[setting.name]?.stringValue ?? ""
            if setting.required == true, text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return .failure(SettingValidationError(message: "'\(setting.title)' is required."))
            }
            return .success(.string(text))
        case .number:
            return parseNumberSetting(setting, rawText: numberTextDrafts[setting.name] ?? "")
        }
    }

    private static func parseNumberSetting(
        _ setting: ExtensionSetting,
        rawText: String
    ) -> Result<JSONValue, SettingValidationError> {
        let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            if setting.required == true {
                return .failure(SettingValidationError(message: "'\(setting.title)' must be a valid number."))
            }
            return .success(.null)
        }
        if let intVal = Int(trimmed) {
            return .success(.int(intVal))
        }
        if let doubleVal = Double(trimmed), doubleVal.isFinite {
            return .success(.double(doubleVal))
        }
        return .failure(SettingValidationError(message: "'\(setting.title)' must be a valid number."))
    }
}

struct SettingValidationError: Error {
    let message: String
}
