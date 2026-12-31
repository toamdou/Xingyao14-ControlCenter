import Foundation
import CoreAudio

// MARK: - Shared param ABI (HAL plugin <-> control center)
//
// Binary-plist dict keys (version 1), exactly as specified for the plugin:
//   version(Int), masterInDb, masterOutDb,
//   bassOn, bassGainDb, bassFreqHz, bassQOct,
//   voiceOn, voiceGainDb, voiceLowHz, voiceHighHz, presenceDb,
//   trebleOn, trebleGainDb, trebleFreqHz,
//   eqOn, eqBands([Float] x10, centers 31,62,125,250,500,1000,2000,4000,8000,16000),
//   widthOn, widthAmount(0..1), widthLowHz, widthHighHz,
//   surroundOn, surroundAmount(0..1),
//   reverbOn, reverbAmount(0..1),
//   compOn, compLevel(0..2), compFreqHz,
//   c1ThrDb, c1RefDb, c1Rate(0..1), c1ReleaseSec, c2ThrDb, c2RefDb, c2Rate, c2ReleaseSec,
//   attOn, attThrDb, drcOn, drcThrDb, drcRate, drcOutDb,
//   limiterOn, limiterThrDb, firOn.
// Ranges are enforced by `clamped()` and mirrored exactly by the plugin's
// xyaudio::NormalizeParams(); readback via xyPr is the normalized/effective
// plist, not the caller's raw bytes. Floating fields travel through C++
// `float`, so clamped() also quantizes them to Float32 to make an exact
// Swift readback comparison possible.

struct AudioParams: Codable, Equatable {
    var version: Int
    var masterInDb: Double
    var masterOutDb: Double

    var bassOn: Bool
    var bassGainDb: Double
    var bassFreqHz: Double
    var bassQOct: Double

    var voiceOn: Bool
    var voiceGainDb: Double
    var voiceLowHz: Double
    var voiceHighHz: Double
    var presenceDb: Double

    var trebleOn: Bool
    var trebleGainDb: Double
    var trebleFreqHz: Double

    var eqOn: Bool
    var eqBands: [Float]

    var widthOn: Bool
    var widthAmount: Double
    var widthLowHz: Double
    var widthHighHz: Double

    var surroundOn: Bool
    var surroundAmount: Double

    var reverbOn: Bool
    var reverbAmount: Double

    var compOn: Bool
    var compLevel: Double
    var compFreqHz: Double
    var c1ThrDb: Double
    var c1RefDb: Double
    var c1Rate: Double
    var c1ReleaseSec: Double
    var c2ThrDb: Double
    var c2RefDb: Double
    var c2Rate: Double
    var c2ReleaseSec: Double

    var attOn: Bool
    var attThrDb: Double

    var drcOn: Bool
    var drcThrDb: Double
    var drcRate: Double
    var drcOutDb: Double

    var limiterOn: Bool
    var limiterThrDb: Double

    var firOn: Bool

    static let eqCentersHz: [Int] = [31, 62, 125, 250, 500, 1000, 2000, 4000, 8000, 16000]
    static let eqBandCount = 10

    init(version: Int = 1,
         masterInDb: Double, masterOutDb: Double,
         bassOn: Bool, bassGainDb: Double, bassFreqHz: Double, bassQOct: Double,
         voiceOn: Bool, voiceGainDb: Double, voiceLowHz: Double, voiceHighHz: Double, presenceDb: Double,
         trebleOn: Bool, trebleGainDb: Double, trebleFreqHz: Double,
         eqOn: Bool, eqBands: [Float],
         widthOn: Bool, widthAmount: Double, widthLowHz: Double, widthHighHz: Double,
         surroundOn: Bool, surroundAmount: Double,
         reverbOn: Bool, reverbAmount: Double,
         compOn: Bool, compLevel: Double, compFreqHz: Double,
         c1ThrDb: Double, c1RefDb: Double, c1Rate: Double, c1ReleaseSec: Double,
         c2ThrDb: Double, c2RefDb: Double, c2Rate: Double, c2ReleaseSec: Double,
         attOn: Bool, attThrDb: Double,
         drcOn: Bool, drcThrDb: Double, drcRate: Double, drcOutDb: Double,
         limiterOn: Bool, limiterThrDb: Double, firOn: Bool) {
        self.version = version
        self.masterInDb = masterInDb
        self.masterOutDb = masterOutDb
        self.bassOn = bassOn
        self.bassGainDb = bassGainDb
        self.bassFreqHz = bassFreqHz
        self.bassQOct = bassQOct
        self.voiceOn = voiceOn
        self.voiceGainDb = voiceGainDb
        self.voiceLowHz = voiceLowHz
        self.voiceHighHz = voiceHighHz
        self.presenceDb = presenceDb
        self.trebleOn = trebleOn
        self.trebleGainDb = trebleGainDb
        self.trebleFreqHz = trebleFreqHz
        self.eqOn = eqOn
        self.eqBands = eqBands
        self.widthOn = widthOn
        self.widthAmount = widthAmount
        self.widthLowHz = widthLowHz
        self.widthHighHz = widthHighHz
        self.surroundOn = surroundOn
        self.surroundAmount = surroundAmount
        self.reverbOn = reverbOn
        self.reverbAmount = reverbAmount
        self.compOn = compOn
        self.compLevel = compLevel
        self.compFreqHz = compFreqHz
        self.c1ThrDb = c1ThrDb
        self.c1RefDb = c1RefDb
        self.c1Rate = c1Rate
        self.c1ReleaseSec = c1ReleaseSec
        self.c2ThrDb = c2ThrDb
        self.c2RefDb = c2RefDb
        self.c2Rate = c2Rate
        self.c2ReleaseSec = c2ReleaseSec
        self.attOn = attOn
        self.attThrDb = attThrDb
        self.drcOn = drcOn
        self.drcThrDb = drcThrDb
        self.drcRate = drcRate
        self.drcOutDb = drcOutDb
        self.limiterOn = limiterOn
        self.limiterThrDb = limiterThrDb
        self.firOn = firOn
    }

    /// Clamps every field to its ABI range; non-finite values fall back per field.
    /// The ranges and the high>low frequency repair match the HAL plugin's
    /// `NormalizeParams()` exactly, and values are quantized to Float32 because
    /// the plugin stores Params as float and serializes the effective values.
    func clamped() -> AudioParams {
        func c(_ v: Double, _ lo: Double, _ hi: Double, _ fallback: Double) -> Double {
            let base = v.isFinite ? min(hi, max(lo, v)) : fallback
            return Double(Float(base))
        }
        var p = self
        p.version = 1
        p.masterInDb = c(p.masterInDb, -12, 12, 0)
        p.masterOutDb = c(p.masterOutDb, -24, 6, 0)
        p.bassGainDb = c(p.bassGainDb, -12, 15, 0)
        p.bassFreqHz = c(p.bassFreqHz, 30, 300, 250)
        p.bassQOct = c(p.bassQOct, 0.3, 3, 0.707)
        p.voiceGainDb = c(p.voiceGainDb, -12, 15, 0)
        p.voiceLowHz = c(p.voiceLowHz, 200, 2000, 500)
        p.voiceHighHz = c(p.voiceHighHz, 1000, 8000, 4000)
        if p.voiceHighHz <= p.voiceLowHz {
            p.voiceHighHz = min(p.voiceLowHz + 100, 8000)
        }
        p.presenceDb = c(p.presenceDb, -6, 12, 0)
        p.trebleGainDb = c(p.trebleGainDb, -12, 15, 0)
        p.trebleFreqHz = c(p.trebleFreqHz, 3000, 12000, 8000)
        var bands = Array(p.eqBands.prefix(Self.eqBandCount))
        while bands.count < Self.eqBandCount { bands.append(0) }
        p.eqBands = bands.map { Float(c(Double($0), -12, 12, 0)) }
        p.widthAmount = c(p.widthAmount, 0, 1, 0.5)
        p.widthLowHz = c(p.widthLowHz, 20, 1000, 200)
        p.widthHighHz = c(p.widthHighHz, 1000, 12000, 4000)
        if p.widthHighHz <= p.widthLowHz {
            p.widthHighHz = min(p.widthLowHz + 100, 12000)
        }
        p.surroundAmount = c(p.surroundAmount, 0, 1, 0.5)
        p.reverbAmount = c(p.reverbAmount, 0, 1, 0.316)
        p.compLevel = c(p.compLevel, 0, 2, 1)
        p.compFreqHz = c(p.compFreqHz, 50, 500, 200)
        p.c1ThrDb = c(p.c1ThrDb, -60, 0, -36)
        p.c1RefDb = c(p.c1RefDb, -30, 0, -12)
        p.c1Rate = c(p.c1Rate, 0, 1, 0.5)
        p.c1ReleaseSec = c(p.c1ReleaseSec, 0.01, 1, 0.15)
        p.c2ThrDb = c(p.c2ThrDb, -60, 0, -36)
        p.c2RefDb = c(p.c2RefDb, -30, 0, -12)
        p.c2Rate = c(p.c2Rate, 0, 1, 0.5)
        p.c2ReleaseSec = c(p.c2ReleaseSec, 0.01, 1, 0.05)
        p.attThrDb = c(p.attThrDb, -30, 0, -18)
        p.drcThrDb = c(p.drcThrDb, -80, 0, -70)
        p.drcRate = c(p.drcRate, 0, 1, 0.97)
        p.drcOutDb = c(p.drcOutDb, -12, 12, 1)
        p.limiterThrDb = c(p.limiterThrDb, -12, 0, -1)
        return p
    }

    // Match the board HAL presets before per-mode adjustments.
    static func factory(forMode mode: Int) -> AudioParams {
        var p = AudioParams(
            masterInDb: 0, masterOutDb: 0,
            bassOn: true, bassGainDb: 6, bassFreqHz: 250, bassQOct: 0.707,
            voiceOn: true, voiceGainDb: 4, voiceLowHz: 500, voiceHighHz: 4000, presenceDb: 0,
            trebleOn: true, trebleGainDb: 4, trebleFreqHz: 8000,
            eqOn: true, eqBands: Array(repeating: 0, count: eqBandCount),
            widthOn: false, widthAmount: 0.5, widthLowHz: 200, widthHighHz: 4000,
            surroundOn: false, surroundAmount: 0.5,
            reverbOn: false, reverbAmount: 0.316228,
            compOn: false, compLevel: 1, compFreqHz: 200,
            c1ThrDb: -36, c1RefDb: -12, c1Rate: 0.5, c1ReleaseSec: 0.15,
            c2ThrDb: -36, c2RefDb: -12, c2Rate: 0.5, c2ReleaseSec: 0.05,
            attOn: true, attThrDb: -12.666667,
            drcOn: false, drcThrDb: -70, drcRate: 0.97, drcOutDb: 1,
            limiterOn: true, limiterThrDb: -1, firOn: true)
        switch mode {
        case 1: // Movie
            p.bassGainDb = 4
            p.trebleOn = false
            p.trebleGainDb = 0
            p.voiceGainDb = 6
            p.widthOn = true
            p.surroundOn = true
            p.reverbOn = true
            p.compOn = true
        case 2: // Gaming
            p.bassGainDb = 4
            p.trebleGainDb = 3
            p.voiceGainDb = 6
            p.widthOn = true
            p.surroundOn = true
            p.reverbOn = true
        case 3: // Communication
            p.bassGainDb = 2
            p.trebleGainDb = 4
            p.voiceGainDb = 8
            p.compOn = true
        default: // Music (0)
            break
        }
        return p.clamped()
    }

 }

// MARK: - Built-in scene EQ presets (17 presets, per mode)

struct EQPreset: Identifiable, Equatable {
    let id: String
    let mode: Int
    let name: String
    let localized: String
    let gains: [Float]
    var label: String { "\(name) · \(localized)" }
}

enum BuiltInEQPresets {
    private static func preset(_ id: String, _ mode: Int, _ name: String, _ localized: String,
                               _ g: [Float]) -> EQPreset {
        EQPreset(id: id, mode: mode, name: name, localized: localized, gains: g)
    }
    static let all: [EQPreset] = [
        // Music (0)
        preset("music.brilliant", 0, "Brilliant", "明亮", [0,0,-1,-2,-2,0,1,4,6,2]),
        preset("music.dynamic", 0, "Dynamic", "动感", [1,5,2,-2,-2,0,0,1,5,2]),
        preset("music.heavybass", 0, "Heavy Bass", "重低音", [2,7,5,0,-1,0,0,0,2,1]),
        preset("music.vocals", 0, "Vocals", "人声", [-3,-3,-2,1,3,4,5,3,3,1]),
        preset("music.custom", 0, "Custom", "自定义", [0,0,0,0,0,0,0,0,0,0]),
        // Movie (1)
        preset("movie.dialogues", 1, "Dialogues", "对白", [-3,-3,-1,1,3,4,5,3,3,1]),
        preset("movie.immersion", 1, "Immersion", "沉浸", [1,4,5,0,-2,-1,0,3,5,3]),
        preset("movie.custom", 1, "Custom", "自定义", [0,0,0,0,0,0,0,0,0,0]),
        // Gaming (2)
        preset("gaming.atmospheric", 2, "Atmospheric", "氛围", [3,8,6,-1,-1,0,0,1,2,3]),
        preset("gaming.fps", 2, "FPS Competition", "竞技", [-10,-2,6,4,0,-1,2,3,2,0]),
        preset("gaming.fast", 2, "Fast-paced", "快节奏", [-6,-1,3,1,0,0,1,5,6,5]),
        preset("gaming.racing", 2, "Racing", "竞速", [1,6,7,1,0,0,0,0,3,6]),
        preset("gaming.custom", 2, "Custom", "自定义", [0,0,0,0,0,0,0,0,0,0]),
        // Communication (3)
        preset("comm.balanced", 3, "Balanced", "均衡", [-12,0,0,-3,-2,0,2,3,1,0]),
        preset("comm.clearchat", 3, "Clear Chat", "清晰通话", [-12,-4,-2,2,0,0,4,4,5,0]),
        preset("comm.livestream", 3, "Livestream", "直播", [-12,3,5,2,3,-4,0,4,5,6]),
        preset("comm.custom", 3, "Custom", "自定义", [0,0,0,0,0,0,0,0,0,0]),
    ]

    /// Built-in presets for one mode, with Custom last.
    static func presets(forMode mode: Int) -> [EQPreset] {
        let list = all.filter { $0.mode == mode }
        return list.filter { $0.name != "Custom" } + list.filter { $0.name == "Custom" }
    }

    static func matching(mode: Int, bands: [Float]) -> EQPreset? {
        guard (0...3).contains(mode), bands.count == AudioParams.eqBandCount else { return nil }
        return all.first { p in
            p.mode == mode && zip(p.gains, bands).allSatisfy { abs($0 - $1) < 0.005 }
        }
    }
}

// MARK: - Local speaker profile facts (read-only, shown in the device tab)

enum AudioProfileFacts {
    static let modeNames = ["音乐", "电影", "游戏", "通话"]
    static let sourceNote = "依据本机扬声器声学配置、模式配置与全局配置（只读）。"

    static let firTapsPerChannel = 2048
    static let firChannelsIdentical = true
    static let firFLSHA256 = "7224c706424713be0ad97588bfc447795a47844c86ac752aade95829007e955b"
    static let firFLFRSHA256 = "9240ff22c6b1a8b2bc971df49798a4010837f87ad2e4363832ded71678c21c2d"

    // Profile-layer values in mode order Music/Movie/Gaming/Communication.
    static let bassBoostState = [1, 1, 1, 1]
    static let bassBoostGainDb: [Double] = [6, 4, 4, 2]
    static let trebleBoostState = [1, 0, 1, 1]
    static let trebleBoostGainDb: [Double] = [4, 0, 3, 4] // Movie: no gain entry, block off
    static let voiceBoostState = [1, 1, 1, 1]
    static let voiceBoostGainDb: [Double] = [4, 6, 6, 8]
    static let upmixState = [0, 1, 1, 0]
    static let hpVirtualSurroundState = [0, 1, 1, 0]
    static let spkVirtualSurroundState = [0, 1, 1, 0]
    static let stereoWideningState = [0, 1, 1, 0]
    static let reverbState = [0, 1, 1, 0]
    static let reverbFilterId = 0
    static let reverbGainDb = -10.0
    static let compressorState = [0, 1, 0, 1]
    static let eqState = [1, 1, 1, 1]
    static let compressorFreq0Hz = 200.0
    static let compressorLevel = 1.0
    static let c1ThresholdDb = -36.0
    static let c1ReferenceDb = -12.0
    static let c1Rate = 0.5
    static let c1ReleaseSec = 0.15
    static let c2ThresholdDb = -36.0
    static let c2ReferenceDb = -12.0
    static let c2Rate = 0.5
    static let c2ReleaseSec = 0.05

    static let drcState = 1
    static let drcThresholdDb = -70.0
    static let drcRate = 0.97
    static let drcOutputGainDb = 1.0
    static let streamLimiterState = 0
    static let masterLimiterState = 1
    static let streamInputGainDb = 0.0
    static let streamOutputGainDb = 0.0
    static let masterInputGainDb = 0.0
    static let masterOutputGainDb = 0.0
    static let device3DDatabaseFilterId = 1
    static let useDeviceOptimizationFilter = 1

    static let bassBoostFrequencyHz = 250.0
    static let bassBoostBandWidthOctave = 0.707
    static let bassBoostDeboostFactor = 0
    static let voiceBoostLowFreqHz = 500.0
    static let voiceBoostHighFreqHz = 4000.0
    static let voiceBoostPresenceGainFactor = 0
    static let voiceBoostDeboostFactor = 0

    static let attenuatorState = 1
    static let attenuatorStereoReductionState = 1
    static let attenuatorFactorBiasPercent = 13.0
    static let attenuatorThresholdsFL: [Float] = [0, -2, -12, -15, -25, -25, -19, -19, -19, -13, -3, 0]
    static let attenuatorThresholdsFR: [Float] = [0, -2, -12, -15, -25, -25, -19, -19, -19, -13, -3, 0]
    static let attenuatorResponseFL: [Float] = [-26.039, -30.830, -31.812, -29.528, -30.013, -30.978, -32.770]
    static let attenuatorResponseFR: [Float] = [-25.887, -29.524, -28.569, -26.221, -26.262, -29.034, -32.646]

    // Global configuration (capture chain is configured but not implemented in the render-only engine).
    static let renderState = 1
    static let captureState = 1
    static let captureAmbientNoiseReductionState = 1
    static let captureAmbientNoiseReductionFloor = 0.0316
    static let captureAmbientNoiseReductionRate = 1.0
    static let captureCompressorState = 1
    static let captureCompressorLevel = 1.0
    static let compressorBandNbr = 2
    static let noiseGateState = 0

    static func stateText(_ values: [Int], mode: Int) -> String {
        guard (0...3).contains(mode), mode < values.count else { return "—" }
        return values[mode] == 1 ? "1（开）" : "0（关）"
    }

    static func valueText(_ values: [Double], mode: Int, unit: String = "") -> String {
        guard (0...3).contains(mode), mode < values.count else { return "—" }
        return String(format: "%.0f%@", values[mode], unit)
    }
}

struct AudioHALStatus: Equatable {
    var route: String?
    var reason: String?
    var frames: Int64?
    var polls: Int64?
    var sampleRate: Double?
    var version: String?
    var mode: Int?
    var enabled: Bool?

    var engineFrames: Int64?
    var tapActive: Bool?
    var badFormat: Bool?
    var firLoaded: Bool?
    var firActive: Bool?
    var lastError: Int64?
    var tapFormat: String?
    var speakerName: String?
    var speakerUID: String?
    var paramsClamped: Bool? = nil
    var ready: Bool { tapActive == true && badFormat == false && sampleRate == 48000 }
}

enum AudioParamsStore {
    static func encodeBinaryPlist(_ p: AudioParams) -> Data? {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        return try? encoder.encode(p.clamped())
    }

    static func decodePlist(_ data: Data) -> AudioParams? {
        let decoder = PropertyListDecoder()
        guard let decoded = try? decoder.decode(AudioParams.self, from: data) else { return nil }
        return decoded.clamped()
    }

    static func key(_ mode: Int) -> String { "speaker.profile.\(mode)" }
    static func profile(_ mode: Int) -> AudioParams {
        if let data = UserDefaults.standard.data(forKey: key(mode)), let saved = decodePlist(data) { return saved }
        return .factory(forMode: mode)
    }
    static func save(_ params: AudioParams, forMode mode: Int) {
        guard (0...3).contains(mode), let data = encodeBinaryPlist(params) else { return }
        UserDefaults.standard.set(data, forKey: key(mode))
    }
}

enum AudioHALClient {
    static let deviceName = "Xingyao Audio Control"

    // Four-char selectors on the plugin control device (AudioObject selectors
    // are 4 chars; the shipped plugin uses 'xyPr'/'xySt', NOT the 5-char
    // spellings). All four properties are declared CFPropertyList by the
    // plugin: values travel as CFObjects (CFNumber for xyMo/xyEn, CFData
    // binary plist for xyPr/xySt) in an 8-byte CFTypeRef slot — see
    // XYAudio/halplugin/probe.mm for the live-verified client pattern this
    // section mirrors (CF slot first, raw bytes fallback, which the plugin
    // Set handlers also accept).
    static let xyMoSelector: AudioObjectPropertySelector = 0x7879_4D6F // 'xyMo' mode Int32 (-1 bypass, 0..3)
    static let xyParamsSelector: AudioObjectPropertySelector = 0x7879_5072 // 'xyPr' params, CFData binary plist
    static let xyStatusSelector: AudioObjectPropertySelector = 0x7879_5374 // 'xySt' status, CFData plist readback
    static let xyEnSelector: AudioObjectPropertySelector = 0x7879_456E // 'xyEn' enable UInt32

    private static func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector,
                                   mScope: kAudioObjectPropertyScopeGlobal,
                                   mElement: kAudioObjectPropertyElementMain)
    }

    private static func hasProperty(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) -> Bool {
        var addr = address(selector)
        return AudioObjectHasProperty(object, &addr)
    }

    /// Tahoe 26.7.6 string-property quirk, measured with a probe against the
    /// built-in speaker (and matching XYAudio/halscripts/xy-audiocontrol.swift):
    /// kAudioDevicePropertyDeviceName returns raw UTF-8 bytes + trailing NUL
    /// (size 17 for "Speaker (Analog)"), NOT a CFStringRef — the classic
    /// `var cf: CFString; &cf` pattern crashes there. But
    /// kAudioObjectPropertyName / Manufacturer / DeviceUID return real
    /// CFStrings (size 8, which is why the legacy XYDSP.mm textProp works for
    /// the built-in speaker). Discriminate by the size query: non-pointer
    /// sizes decode as raw bytes; pointer-sized results first try a raw-byte
    /// decode and accept it only if it is a plausible printable string (a
    /// CFString pointer's bytes contain NUL/control garbage and fail), then
    /// fall back to the CFString read. Raw-byte attempts never crash, and the
    /// CFString read is only attempted when the bytes were not a plausible
    /// string, so the crash case (raw bytes mistaken for a pointer) is avoided.
    private static func stringProp(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
        var addr = address(selector)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(object, &addr, 0, nil, &size) == noErr, size > 0 else {
            return nil
        }
        func plausible(_ string: String) -> Bool {
            !string.isEmpty && string.unicodeScalars.allSatisfy {
                !CharacterSet.controlCharacters.contains($0)
            }
        }
        // `allowUTF16` must stay false for pointer-sized results: decoding a
        // CFString pointer's bytes as UTF-16 "succeeds" into plausible-looking
        // garbage (CJK code points, no controls) and would shadow the real
        // CFString read below. Raw Tahoe strings are UTF-8, so for the
        // ambiguous size only a printable UTF-8 decode counts as raw bytes;
        // the UTF-16 trial is kept for non-pointer sizes (cannot be a pointer).
        func bytesDecode(allowUTF16: Bool) -> String? {
            var buf = [UInt8](repeating: 0, count: Int(size))
            var readSize = size
            let status = buf.withUnsafeMutableBufferPointer { bp in
                AudioObjectGetPropertyData(object, &addr, 0, nil, &readSize, UnsafeMutableRawPointer(bp.baseAddress!))
            }
            guard status == noErr else { return nil }
            while let last = buf.last, last == 0 { buf.removeLast() }
            if let string = String(bytes: buf, encoding: .utf8), plausible(string) { return string }
            if allowUTF16, let string = String(bytes: buf, encoding: .utf16), plausible(string) { return string }
            return nil
        }
        if size != UInt32(MemoryLayout<CFString?>.size) {
            return bytesDecode(allowUTF16: true)
        }
        if let string = bytesDecode(allowUTF16: false) { return string }
        let cfPtr = UnsafeMutablePointer<CFString?>.allocate(capacity: 1)
        cfPtr.initialize(to: nil)
        defer { cfPtr.deinitialize(count: 1); cfPtr.deallocate() }
        var cfSize = size
        guard AudioObjectGetPropertyData(object, &addr, 0, nil, &cfSize, cfPtr) == noErr,
              let cfValue = cfPtr.pointee else { return nil }
        let string = cfValue as String
        return plausible(string) ? string : nil
    }

    private static func deviceName(of object: AudioObjectID) -> String? {
        stringProp(object, kAudioDevicePropertyDeviceName)
            ?? stringProp(object, kAudioObjectPropertyName)
    }

    static func deviceIDs() -> [AudioObjectID] {
        var addr = address(kAudioHardwarePropertyDevices)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size) == noErr, size > 0 else {
            return []
        }
        let count = Int(size) / MemoryLayout<AudioObjectID>.size
        guard count > 0 else { return [] }
        let buffer = UnsafeMutablePointer<AudioObjectID>.allocate(capacity: count)
        defer { buffer.deallocate() }
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, buffer) == noErr else {
            return []
        }
        return UnsafeBufferPointer(start: buffer, count: count).filter { $0 != kAudioObjectUnknown }
    }

    /// Finds the plugin control device: first by name
    /// ("Xingyao Audio Control" + xyMo present), then by selector availability
    /// (any device exposing all four xy* selectors).
    static func findDevice() -> AudioObjectID? {
        let ids = deviceIDs()
        for id in ids where deviceName(of: id) == deviceName && hasProperty(id, xyMoSelector) {
            return id
        }
        for id in ids where hasProperty(id, xyMoSelector) && hasProperty(id, xyParamsSelector)
            && hasProperty(id, xyStatusSelector) && hasProperty(id, xyEnSelector) {
            return id
        }
        return nil
    }

    /// Default output device when it is the built-in VoodooHDA
    /// "Speaker (Analog)" at 48 kHz; nil otherwise.
    static func speakerDeviceID() -> AudioObjectID? {
        var addr = address(kAudioHardwarePropertyDefaultOutputDevice)
        var device: AudioObjectID = 0
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &device) == noErr,
              device != kAudioObjectUnknown else { return nil }
        let name = stringProp(device, kAudioObjectPropertyName) ?? ""
        let manufacturer = stringProp(device, kAudioObjectPropertyManufacturer) ?? ""
        var rateAddr = address(kAudioDevicePropertyNominalSampleRate)
        var rate: Float64 = 0
        var rateSize = UInt32(MemoryLayout<Float64>.size)
        guard AudioObjectGetPropertyData(device, &rateAddr, 0, nil, &rateSize, &rate) == noErr else { return nil }
        return name == "Speaker (Analog)" && manufacturer.contains("Voodoo") && rate == 48000 ? device : nil
    }

    /// Check the default output before enabling the built-in speaker effect.
    static func speakerReady() -> Bool { speakerDeviceID() != nil }

    // MARK: Real system output volume / mute (controls on Speaker (Analog))
    //
    // The virtual "Xingyao Audio Control" device intentionally has no volume or
    // mute control (its output stream is a silence sink), so these read/write
    // the real output device's CoreAudio volume controls (kAudioVolumeControlClassID
    // scalar values and kAudioMuteControlClassID boolean), never a fake control.

    struct SpeakerOutputState: Equatable {
        var volume: Double?
        var muted: Bool?
    }

    private static func controlList(_ device: AudioObjectID) -> [AudioObjectID] {
        var addr = AudioObjectPropertyAddress(mSelector: kAudioObjectPropertyControlList,
                                              mScope: kAudioObjectPropertyScopeGlobal,
                                              mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(device, &addr, 0, nil, &size) == noErr, size > 0 else { return [] }
        let count = Int(size) / MemoryLayout<AudioObjectID>.size
        guard count > 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(device, &addr, 0, nil, &size, &ids) == noErr else { return [] }
        return ids
    }

    private static func controlUInt32(_ control: AudioObjectID, _ selector: AudioObjectPropertySelector) -> UInt32? {
        var addr = address(selector)
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(control, &addr, 0, nil, &size, &value) == noErr else { return nil }
        return value
    }

    private static func outputVolumeControls(_ device: AudioObjectID) -> [AudioObjectID] {
        let all = controlList(device).filter {
            controlUInt32($0, kAudioObjectPropertyClass) == kAudioVolumeControlClassID &&
            controlUInt32($0, kAudioControlPropertyScope) == kAudioObjectPropertyScopeOutput
        }
        let channelControls = all.filter { (controlUInt32($0, kAudioControlPropertyElement) ?? 0) != 0 }
        return channelControls.isEmpty ? all : channelControls
    }

    private static func outputMuteControl(_ device: AudioObjectID) -> AudioObjectID? {
        controlList(device).first {
            controlUInt32($0, kAudioObjectPropertyClass) == kAudioMuteControlClassID &&
            controlUInt32($0, kAudioControlPropertyScope) == kAudioObjectPropertyScopeOutput
        }
    }

    private static func readControlScalar(_ control: AudioObjectID) -> Double? {
        var addr = address(kAudioLevelControlPropertyScalarValue)
        var value: Float32 = 0
        var size = UInt32(MemoryLayout<Float32>.size)
        guard AudioObjectGetPropertyData(control, &addr, 0, nil, &size, &value) == noErr else { return nil }
        return Double(value)
    }

    private static func writeControlScalar(_ control: AudioObjectID, _ value: Float32) -> Bool {
        var addr = address(kAudioLevelControlPropertyScalarValue)
        var v = value
        return AudioObjectSetPropertyData(control, &addr, 0, nil, UInt32(MemoryLayout<Float32>.size), &v) == noErr
    }

    static func readSpeakerOutput() -> SpeakerOutputState? {
        guard let device = speakerDeviceID() else { return nil }
        let scalars = outputVolumeControls(device).compactMap(readControlScalar)
        let volume = scalars.isEmpty ? nil : scalars.reduce(0, +) / Double(scalars.count)
        var muted: Bool?
        if let mute = outputMuteControl(device), let value = controlUInt32(mute, kAudioBooleanControlPropertyValue) {
            muted = value != 0
        }
        return SpeakerOutputState(volume: volume, muted: muted)
    }

    static func setSpeakerOutputVolume(_ value: Double) -> Double? {
        guard let device = speakerDeviceID() else { return nil }
        let controls = outputVolumeControls(device)
        guard !controls.isEmpty else { return nil }
        let clamped = Float32(min(1, max(0, value.isFinite ? value : 0)))
        guard controls.allSatisfy({ writeControlScalar($0, clamped) }) else { return nil }
        return readSpeakerOutput()?.volume
    }

    static func setSpeakerOutputMuted(_ muted: Bool) -> Bool? {
        guard let device = speakerDeviceID(), let control = outputMuteControl(device) else { return nil }
        var addr = address(kAudioBooleanControlPropertyValue)
        var v: UInt32 = muted ? 1 : 0
        guard AudioObjectSetPropertyData(control, &addr, 0, nil, UInt32(MemoryLayout<UInt32>.size), &v) == noErr else { return nil }
        return readSpeakerOutput()?.muted
    }

    // MARK: Writes

    private static func setInt32(_ value: Int32, device: AudioObjectID, selector: AudioObjectPropertySelector) -> Bool {
        var addr = address(selector)
        var v = value
        return AudioObjectSetPropertyData(device, &addr, 0, nil, UInt32(MemoryLayout<Int32>.size), &v) == noErr
    }

    private static func setUInt32(_ value: UInt32, device: AudioObjectID, selector: AudioObjectPropertySelector) -> Bool {
        var addr = address(selector)
        var v = value
        return AudioObjectSetPropertyData(device, &addr, 0, nil, UInt32(MemoryLayout<UInt32>.size), &v) == noErr
    }

    private static func setData(_ data: Data, device: AudioObjectID, selector: AudioObjectPropertySelector) -> Bool {
        var addr = address(selector)
        return data.withUnsafeBytes { raw in
            AudioObjectSetPropertyData(device, &addr, 0, nil, UInt32(data.count), raw.baseAddress!) == noErr
        }
    }

    /// CFPropertyList-typed property write: the value travels as a CFObject
    /// in an 8-byte slot (live-verified pattern from XYAudio/halplugin/probe.mm).
    private static func setCFObject(_ object: CFTypeRef, device: AudioObjectID,
                                    selector: AudioObjectPropertySelector) -> Bool {
        var addr = address(selector)
        let slot = UnsafeMutablePointer<CFTypeRef?>.allocate(capacity: 1)
        slot.initialize(to: object)
        defer { slot.deinitialize(count: 1); slot.deallocate() }
        return AudioObjectSetPropertyData(device, &addr, 0, nil,
                                          UInt32(MemoryLayout<CFTypeRef?>.size), slot) == noErr
    }

    private static func setCFNumber(_ value: Int64, device: AudioObjectID,
                                    selector: AudioObjectPropertySelector) -> Bool {
        var v = value
        let number = withUnsafePointer(to: &v) { CFNumberCreate(nil, CFNumberType.sInt64Type, $0) }
        guard let number else { return false }
        return setCFObject(number, device: device, selector: selector)
    }

    static func setEnabled(_ on: Bool, device: AudioObjectID) -> Bool {
        // CFNumber slot first (the plugin's declared transport); the plugin
        // Set handlers also accept a raw UInt32, kept as fallback.
        if setCFNumber(on ? 1 : 0, device: device, selector: xyEnSelector) { return true }
        return setUInt32(on ? 1 : 0, device: device, selector: xyEnSelector)
    }

    static func setMode(_ mode: Int, device: AudioObjectID) -> Bool {
        let clamped = Int64(min(3, max(-1, mode)))
        if setCFNumber(clamped, device: device, selector: xyMoSelector) { return true }
        return setInt32(Int32(clamped), device: device, selector: xyMoSelector)
    }

    static func setParams(_ params: AudioParams, device: AudioObjectID) -> Bool {
        guard let data = AudioParamsStore.encodeBinaryPlist(params) else { return false }
        // CFData(slot) of the binary plist first; raw plist bytes fallback
        // (the plugin's xyPr Set handler accepts both forms).
        let cfData: CFData? = data.withUnsafeBytes { raw in
            CFDataCreate(nil, raw.baseAddress!.assumingMemoryBound(to: UInt8.self), data.count)
        }
        if let cfData {
            if setCFObject(cfData, device: device, selector: xyParamsSelector) { return true }
        }
        return setData(data, device: device, selector: xyParamsSelector)
    }

    // MARK: Reads

    /// Reads a CFPropertyList-typed data property. Mirrors the live-verified
    /// probe.mm pattern: size query first — a pointer-sized (8-byte) result
    /// means the value arrives as a CFData object in a CFTypeRef slot; any
    /// other size is treated as raw bytes.
    private static func dataProp(_ device: AudioObjectID, _ selector: AudioObjectPropertySelector) -> Data? {
        var addr = address(selector)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(device, &addr, 0, nil, &size) == noErr, size > 0 else { return nil }
        if size == UInt32(MemoryLayout<CFTypeRef?>.size) {
            let slot = UnsafeMutablePointer<CFTypeRef?>.allocate(capacity: 1)
            slot.initialize(to: nil)
            defer { slot.deinitialize(count: 1); slot.deallocate() }
            var slotSize = size
            guard AudioObjectGetPropertyData(device, &addr, 0, nil, &slotSize, slot) == noErr,
                  let object = slot.pointee else { return nil }
            guard CFGetTypeID(object) == CFDataGetTypeID() else { return nil }
            let cfData = object as! CFData
            let length = CFDataGetLength(cfData)
            var data = Data(count: length)
            if length > 0 {
                data.withUnsafeMutableBytes { raw in
                    CFDataGetBytes(cfData, CFRange(location: 0, length: length),
                                   raw.baseAddress!.assumingMemoryBound(to: UInt8.self))
                }
            }
            return data
        }
        var data = Data(count: Int(size))
        let rc = data.withUnsafeMutableBytes { raw in
            AudioObjectGetPropertyData(device, &addr, 0, nil, &size, raw.baseAddress!)
        }
        guard rc == noErr else { return nil }
        if Int(size) < data.count { data = Data(data.prefix(Int(size))) }
        return data
    }

    static func readParams(device: AudioObjectID) -> AudioParams? {
        dataProp(device, xyParamsSelector).flatMap(AudioParamsStore.decodePlist)
    }

    static func readStatus(device: AudioObjectID) -> AudioHALStatus? {
        guard let data = dataProp(device, xyStatusSelector) else { return nil }
        return parseStatus(data)
    }

    static func parseStatus(_ data: Data) -> AudioHALStatus? {
        guard let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
              let dict = plist as? [String: Any] else { return nil }
        var lowered: [String: Any] = [:]
        for (key, value) in dict where lowered[key.lowercased()] == nil {
            lowered[key.lowercased()] = value
        }
        func value(forKeys keys: [String]) -> Any? {
            for key in keys {
                if let value = lowered[key.lowercased()] { return value }
            }
            return nil
        }
        func stringValue(_ keys: [String]) -> String? {
            guard let value = value(forKeys: keys) else { return nil }
            if let string = value as? String { return string }
            if let number = value as? NSNumber { return "\(number.intValue)" }
            return nil
        }
        func int64Value(_ keys: [String]) -> Int64? {
            guard let value = value(forKeys: keys) else { return nil }
            if let number = value as? NSNumber { return number.int64Value }
            if let string = value as? String { return Int64(string) }
            return nil
        }
        func doubleValue(_ keys: [String]) -> Double? {
            guard let value = value(forKeys: keys) else { return nil }
            if let number = value as? NSNumber { return number.doubleValue }
            if let string = value as? String { return Double(string) }
            return nil
        }
        func boolValue(_ keys: [String]) -> Bool? {
            guard let value = value(forKeys: keys) else { return nil }
            if let bool = value as? Bool { return bool }
            if let number = value as? NSNumber { return number.boolValue }
            if let string = value as? String { return string == "1" || string.lowercased() == "true" }
            return nil
        }
        return AudioHALStatus(
            route: stringValue(["route", "routing", "state", "status", "path"]),
            reason: stringValue(["reason", "lastError", "bypassReason", "cause"]),
            frames: int64Value(["frames", "frameCount", "totalFrames", "processedFrames", "count"]),
            polls: int64Value(["polls", "pollCount"]),
            sampleRate: doubleValue(["sampleRate", "rate", "fs", "samplingRate"]),
            version: stringValue(["version", "pluginVersion", "ver"]),
            mode: int64Value(["mode", "xyMo"]).map { Int($0) },
            enabled: boolValue(["enabled", "enable", "xyEn", "isEnabled"]),
            engineFrames: int64Value(["engineFrames"]),
            tapActive: boolValue(["tapActive"]),
            badFormat: boolValue(["badFormat"]),
            firLoaded: boolValue(["firLoaded"]),
            firActive: boolValue(["firActive"]),
            lastError: int64Value(["lastError"]),
            tapFormat: stringValue(["tapFormat"]),
            speakerName: stringValue(["speakerName"]),
            speakerUID: stringValue(["speakerUID"]),
            paramsClamped: boolValue(["paramsClamped"]))
    }
}
