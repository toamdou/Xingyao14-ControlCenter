import SwiftUI

struct SoundPicker: View {
    @ObservedObject var sound: SpeakerController
    var body: some View {
        Picker("音效模式", selection: Binding(get: { sound.mode }, set: sound.select)) {
            ForEach(-1..<4, id: \.self) { index in Text(SpeakerController.names[index+1]).tag(index) }
        }.disabled(!sound.available)
    }
}

struct SpeakerSettings: View {
    @ObservedObject var sound: SpeakerController
    @State private var eqOpen = false
    @State private var spaceOpen = false
    var body: some View {
        Section("Nahimic 音效") {
            SoundPicker(sound: sound).pickerStyle(.segmented).labelsHidden()
            if let error = sound.failure { Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.orange) }
            if !sound.available || sound.message == "音效未生效" { Text(sound.message).foregroundStyle(.secondary) }
        }
        if sound.available && sound.mode >= 0 {
            Section("音色") {
                effect("低音", \.bassOn, \.bassGainDb)
                effect("人声", \.voiceOn, \.voiceGainDb)
                effect("高音", \.trebleOn, \.trebleGainDb)
                level("输出增益", binding(\.masterOutDb), -24...6)
            }
            Section {
                DisclosureGroup("空间与动态", isExpanded: $spaceOpen) {
                    effect("声场宽度", \.widthOn, \.widthAmount, 0...1)
                    effect("环绕", \.surroundOn, \.surroundAmount, 0...1)
                    effect("混响", \.reverbOn, \.reverbAmount, 0...1)
                    effect("压缩", \.compOn, \.compLevel, 0...2)
                }
                DisclosureGroup("十段均衡器", isExpanded: $eqOpen) {
                    Toggle("启用均衡器", isOn: binding(\.eqOn))
                    ForEach(AudioParams.eqCentersHz.indices, id: \.self) { i in
                        let hz = AudioParams.eqCentersHz[i]
                        level(hz < 1000 ? "\(hz) Hz" : "\(hz/1000) kHz", Binding(get: { Double(sound.params.eqBands[i]) }, set: { v in sound.edit { $0.eqBands[i] = Float(v) } }), -12...12)
                            .disabled(!sound.params.eqOn)
                    }
                }
            }
            Section {
                Button("恢复本模式默认值", action: sound.reset)
                    .disabled(sound.params == .factory(forMode: sound.mode))
            } footer: { Text("每个模式分别保存调整。") }
        }
    }
    private func binding<T>(_ key: WritableKeyPath<AudioParams,T>) -> Binding<T> {
        Binding(get: { sound.params[keyPath:key] }, set: { v in sound.edit { $0[keyPath:key] = v } })
    }
    private func effect(_ name: String, _ enabled: WritableKeyPath<AudioParams,Bool>, _ gain: WritableKeyPath<AudioParams,Double>, _ range: ClosedRange<Double> = -12...15) -> some View {
        HStack {
            Toggle(name, isOn: binding(enabled)).toggleStyle(.checkbox).frame(width: 94, alignment: .leading)
            slider(name, binding(gain), range).disabled(!sound.params[keyPath:enabled])
        }
    }
    private func level(_ name: String, _ value: Binding<Double>, _ range: ClosedRange<Double>) -> some View {
        HStack {
            Text(name).frame(width: 94, alignment: .leading)
            slider(name, value, range)
        }
    }
    private func slider(_ name: String, _ value: Binding<Double>, _ range: ClosedRange<Double>) -> some View {
        let db = range.lowerBound < 0
        let label = db ? String(format: "%+.1f dB", value.wrappedValue) : String(format: "%.0f%%", 100 * value.wrappedValue / range.upperBound)
        return HStack {
            Slider(value: value, in: range, step: db ? 0.5 : 0.01, onEditingChanged: { if !$0 { sound.flush() } })
                .accessibilityLabel(name).accessibilityValue(label)
            Text(label).monospacedDigit().foregroundStyle(.secondary).frame(width: 75, alignment: .trailing)
        }
    }
}
