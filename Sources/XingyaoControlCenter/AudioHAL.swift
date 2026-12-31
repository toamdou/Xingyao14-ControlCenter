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
    var version: Int = 2
    var masterInDb: Double = 0
    var masterOutDb: Double = 0
    var streamInDb: Double = 0
    var streamOutDb: Double = 0

    var bassOn = false
    var bassGainDb: Double = 0
    var bassFreqHz: Double = 250
    var bassQOct: Double = 0.707

    var voiceOn = false
    var voiceGainDb: Double = 0
    var voiceLowHz: Double = 500
    var voiceHighHz: Double = 4000
    var presenceDb: Double = 0

    var trebleOn = false
    var trebleGainDb: Double = 0
    var trebleFreqHz: Double = 8000

    var eqOn = false
    var eqBands: [Float] = Array(repeating: 0, count: 10)

    var widthOn = false
    var widthAmount: Double = 0.5
    var widthLowHz: Double = 200
    var widthHighHz: Double = 4000

    var upmixOn = false
    var upmixAmount: Double = 0.5

    var surroundOn = false
    var surroundAmount: Double = 0.5

    var hp3dOn = false
    var hp3dAmount: Double = 0.5
    var hp3dFilterId: Double = 0
    var device3DOn = false
    var device3DAmount: Double = 0.5
    var device3DFilterId: Double = 1

    var reverbOn = false
    var reverbAmount: Double = 0
    var reverbFilterId: Double = 0
    var reverbDelaySec: Double = 0
    var reverbGainFactor: Double = 1

    var compOn = false
    var compLevel: Double = 1
    var compFreqHz: Double = 200
    var c1ThrDb: Double = -36
    var c1RefDb: Double = -12
    var c1Rate: Double = 0.5
    var c1ReleaseSec: Double = 0.15
    var c2ThrDb: Double = -36
    var c2RefDb: Double = -12
    var c2Rate: Double = 0.5
    var c2ReleaseSec: Double = 0.05
    var compAttackSec: Double = 0.005
    var compOutGainDb: Double = 0

    var attOn = false
    var attThresholdsFL: [Float] = [0, -2, -12, -15, -25, -25, -19, -19, -19, -13, -3, 0]
    var attThresholdsFR: [Float] = [0, -2, -12, -15, -25, -25, -19, -19, -19, -13, -3, 0]
    var attResponseFL: [Float] = [-26.039124, -30.829781, -31.811844, -29.527506, -30.013275, -30.977524, -32.769974]
    var attResponseFR: [Float] = [-25.887238, -29.524450, -28.568857, -26.220560, -26.261875, -29.034369, -32.646328]
    var attBiasPercent: Double = 13
    var attStereoReduction = true
    var attSmartness = false

    var drcOn = false
    var drcThrDb: Double = -70
    var drcRate: Double = 0.97
    var drcOutDb: Double = 1
    var drcAttackSec: Double = 0.005
    var drcReleaseSec: Double = 0.1

    var streamLimiterOn = false
    var streamLimiterThrDb: Double = -1

    var limiterOn = false
    var limiterThrDb: Double = -1
    var limiterReleaseSec: Double = 0.05

    var firOn = false

    var deviceEqOn = false
    var deviceEqBands: [Float] = Array(repeating: 0, count: 10)

    var corrEqOn = false
    var corrLowFreqHz: Double = 100
    var corrLowGainDb: Double = 0
    var corrPeakFreqHz: Double = 1000
    var corrPeakGainDb: Double = 0
    var corrPeakQ: Double = 1
    var corrHighFreqHz: Double = 8000
    var corrHighGainDb: Double = 0

    var mbCompOn = false
    var mbBandNbr: Double = 2
    var mbFreq1: Double = 120
    var mbFreq2: Double = 800
    var mbFreq3: Double = 4000
    var mbOutDb1: Double = 0
    var mbOutDb2: Double = 0
    var mbOutDb3: Double = 0
    var mbOutDb4: Double = 0

    var bassEnhOn = false
    var bassEnhFilterType: Double = 0
    var bassEnhFreqMaxHz: Double = 80
    var bassEnhFreqThreshHz: Double = 200
    var bassEnhGainMaxDb: Double = 6
    var bassEnhThreshDb: Double = -36
    var bassEnhQ: Double = 0.707

    var clipperOn = false
    var clipperThreshold: Double = 0.98

    var volumeBoostOn = false
    var volumeBoostGainDb: Double = 0
    var renderVolumeSupportDb: Double = 0

    var renderAnrOn = false
    var renderAnrFloor: Double = 0.0316
    var renderAnrRate: Double = 1

    var captureOn = false
    var captureEqOn = false
    var captureEqBands: [Float] = Array(repeating: 0, count: 10)
    var captureCompOn = false
    var captureCompLevel: Double = 1
    var captureCompThrDb: Double = -24
    var captureCompRefDb: Double = -12
    var captureCompRate: Double = 0.5
    var captureCompAttackSec: Double = 0.005
    var captureCompReleaseSec: Double = 0.1
    var captureAnrOn = false
    var captureAnrFloor: Double = 0.0316
    var captureAnrRate: Double = 1
    var noiseGateOn = false
    var noiseGateThrDb: Double = -50
    var noiseGateAttndB: Double = -24
    var noiseGateAttackSec: Double = 0.005
    var noiseGateReleaseSec: Double = 0.1

    var commOn = false
    var commInDb: Double = 0
    var commOutDb: Double = 0
    var commFilterOn = false
    var commFilterBandsOn: [Bool] = Array(repeating: false, count: 5)
    var commFilterFreqHz: [Float] = [200, 500, 1000, 2500, 6000]
    var commFilterGainDb: [Float] = Array(repeating: 0, count: 5)
    var commFilterQ: [Float] = Array(repeating: 1, count: 5)
    var commCompOn = false
    var commCompLevel: Double = 1
    var commCompThrDb: Double = -24
    var commCompRefDb: Double = -12
    var commCompRate: Double = 0.5
    var commCompAttackSec: Double = 0.005
    var commCompReleaseSec: Double = 0.1
    var commNoiseGateOn = false
    var commNoiseGateThrDb: Double = -50
    var commNoiseGateAttndB: Double = -24
    var commNoiseGateAttackSec: Double = 0.005
    var commNoiseGateReleaseSec: Double = 0.1
    var commAnrOn = false
    var commAnrFloor: Double = 0.0316
    var commAnrRate: Double = 1

    static let eqCentersHz: [Int] = [31, 62, 125, 250, 500, 1000, 2000, 4000, 8000, 16000]
    static let eqBandCount = 10

    init() {}

    /// Backward-compatible decoding: missing fields (old schema v1 profiles)
    /// fall back to the same neutral defaults as xyaudio::Params; old key
    /// `attThrDb` is ignored because thresholds are now per-band arrays.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func v<T: Decodable>(_ key: CodingKeys, _ def: T) -> T {
            (try? c.decodeIfPresent(T.self, forKey: key)) ?? def
        }
        version = v(.version, 1)
        masterInDb = v(.masterInDb, 0); masterOutDb = v(.masterOutDb, 0)
        streamInDb = v(.streamInDb, 0); streamOutDb = v(.streamOutDb, 0)
        bassOn = v(.bassOn, false); bassGainDb = v(.bassGainDb, 0)
        bassFreqHz = v(.bassFreqHz, 250); bassQOct = v(.bassQOct, 0.707)
        voiceOn = v(.voiceOn, false); voiceGainDb = v(.voiceGainDb, 0)
        voiceLowHz = v(.voiceLowHz, 500); voiceHighHz = v(.voiceHighHz, 4000)
        presenceDb = v(.presenceDb, 0)
        trebleOn = v(.trebleOn, false); trebleGainDb = v(.trebleGainDb, 0)
        trebleFreqHz = v(.trebleFreqHz, 8000)
        eqOn = v(.eqOn, false); eqBands = v(.eqBands, Array(repeating: 0, count: 10))
        widthOn = v(.widthOn, false); widthAmount = v(.widthAmount, 0.5)
        widthLowHz = v(.widthLowHz, 200); widthHighHz = v(.widthHighHz, 4000)
        upmixOn = v(.upmixOn, false); upmixAmount = v(.upmixAmount, 0.5)
        surroundOn = v(.surroundOn, false); surroundAmount = v(.surroundAmount, 0.5)
        hp3dOn = v(.hp3dOn, false); hp3dAmount = v(.hp3dAmount, 0.5)
        hp3dFilterId = v(.hp3dFilterId, 0)
        device3DOn = v(.device3DOn, false); device3DAmount = v(.device3DAmount, 0.5)
        device3DFilterId = v(.device3DFilterId, 1)
        reverbOn = v(.reverbOn, false); reverbAmount = v(.reverbAmount, 0)
        reverbFilterId = v(.reverbFilterId, 0); reverbDelaySec = v(.reverbDelaySec, 0)
        reverbGainFactor = v(.reverbGainFactor, 1)
        compOn = v(.compOn, false); compLevel = v(.compLevel, 1); compFreqHz = v(.compFreqHz, 200)
        c1ThrDb = v(.c1ThrDb, -36); c1RefDb = v(.c1RefDb, -12)
        c1Rate = v(.c1Rate, 0.5); c1ReleaseSec = v(.c1ReleaseSec, 0.15)
        c2ThrDb = v(.c2ThrDb, -36); c2RefDb = v(.c2RefDb, -12)
        c2Rate = v(.c2Rate, 0.5); c2ReleaseSec = v(.c2ReleaseSec, 0.05)
        compAttackSec = v(.compAttackSec, 0.005); compOutGainDb = v(.compOutGainDb, 0)
        attOn = v(.attOn, false)
        attThresholdsFL = v(.attThresholdsFL, [0, -2, -12, -15, -25, -25, -19, -19, -19, -13, -3, 0])
        attThresholdsFR = v(.attThresholdsFR, [0, -2, -12, -15, -25, -25, -19, -19, -19, -13, -3, 0])
        attResponseFL = v(.attResponseFL, [-26.039124, -30.829781, -31.811844, -29.527506, -30.013275, -30.977524, -32.769974])
        attResponseFR = v(.attResponseFR, [-25.887238, -29.524450, -28.568857, -26.220560, -26.261875, -29.034369, -32.646328])
        attBiasPercent = v(.attBiasPercent, 13); attStereoReduction = v(.attStereoReduction, true)
        attSmartness = v(.attSmartness, false)
        drcOn = v(.drcOn, false); drcThrDb = v(.drcThrDb, -70); drcRate = v(.drcRate, 0.97)
        drcOutDb = v(.drcOutDb, 1); drcAttackSec = v(.drcAttackSec, 0.005)
        drcReleaseSec = v(.drcReleaseSec, 0.1)
        streamLimiterOn = v(.streamLimiterOn, false); streamLimiterThrDb = v(.streamLimiterThrDb, -1)
        limiterOn = v(.limiterOn, false); limiterThrDb = v(.limiterThrDb, -1)
        limiterReleaseSec = v(.limiterReleaseSec, 0.05)
        firOn = v(.firOn, false)
        deviceEqOn = v(.deviceEqOn, false)
        deviceEqBands = v(.deviceEqBands, Array(repeating: 0, count: 10))
        corrEqOn = v(.corrEqOn, false); corrLowFreqHz = v(.corrLowFreqHz, 100)
        corrLowGainDb = v(.corrLowGainDb, 0); corrPeakFreqHz = v(.corrPeakFreqHz, 1000)
        corrPeakGainDb = v(.corrPeakGainDb, 0); corrPeakQ = v(.corrPeakQ, 1)
        corrHighFreqHz = v(.corrHighFreqHz, 8000); corrHighGainDb = v(.corrHighGainDb, 0)
        mbCompOn = v(.mbCompOn, false); mbBandNbr = v(.mbBandNbr, 2)
        mbFreq1 = v(.mbFreq1, 120); mbFreq2 = v(.mbFreq2, 800); mbFreq3 = v(.mbFreq3, 4000)
        mbOutDb1 = v(.mbOutDb1, 0); mbOutDb2 = v(.mbOutDb2, 0)
        mbOutDb3 = v(.mbOutDb3, 0); mbOutDb4 = v(.mbOutDb4, 0)
        bassEnhOn = v(.bassEnhOn, false); bassEnhFilterType = v(.bassEnhFilterType, 0)
        bassEnhFreqMaxHz = v(.bassEnhFreqMaxHz, 80); bassEnhFreqThreshHz = v(.bassEnhFreqThreshHz, 200)
        bassEnhGainMaxDb = v(.bassEnhGainMaxDb, 6); bassEnhThreshDb = v(.bassEnhThreshDb, -36)
        bassEnhQ = v(.bassEnhQ, 0.707)
        clipperOn = v(.clipperOn, false); clipperThreshold = v(.clipperThreshold, 0.98)
        volumeBoostOn = v(.volumeBoostOn, false); volumeBoostGainDb = v(.volumeBoostGainDb, 0)
        renderVolumeSupportDb = v(.renderVolumeSupportDb, 0)
        renderAnrOn = v(.renderAnrOn, false); renderAnrFloor = v(.renderAnrFloor, 0.0316)
        renderAnrRate = v(.renderAnrRate, 1)
        captureOn = v(.captureOn, false); captureEqOn = v(.captureEqOn, false)
        captureEqBands = v(.captureEqBands, Array(repeating: 0, count: 10))
        captureCompOn = v(.captureCompOn, false); captureCompLevel = v(.captureCompLevel, 1)
        captureCompThrDb = v(.captureCompThrDb, -24); captureCompRefDb = v(.captureCompRefDb, -12)
        captureCompRate = v(.captureCompRate, 0.5); captureCompAttackSec = v(.captureCompAttackSec, 0.005)
        captureCompReleaseSec = v(.captureCompReleaseSec, 0.1)
        captureAnrOn = v(.captureAnrOn, false); captureAnrFloor = v(.captureAnrFloor, 0.0316)
        captureAnrRate = v(.captureAnrRate, 1)
        noiseGateOn = v(.noiseGateOn, false); noiseGateThrDb = v(.noiseGateThrDb, -50)
        noiseGateAttndB = v(.noiseGateAttndB, -24); noiseGateAttackSec = v(.noiseGateAttackSec, 0.005)
        noiseGateReleaseSec = v(.noiseGateReleaseSec, 0.1)
        commOn = v(.commOn, false); commInDb = v(.commInDb, 0); commOutDb = v(.commOutDb, 0)
        commFilterOn = v(.commFilterOn, false)
        commFilterBandsOn = v(.commFilterBandsOn, Array(repeating: false, count: 5))
        commFilterFreqHz = v(.commFilterFreqHz, [200, 500, 1000, 2500, 6000])
        commFilterGainDb = v(.commFilterGainDb, Array(repeating: 0, count: 5))
        commFilterQ = v(.commFilterQ, Array(repeating: 1, count: 5))
        commCompOn = v(.commCompOn, false); commCompLevel = v(.commCompLevel, 1)
        commCompThrDb = v(.commCompThrDb, -24); commCompRefDb = v(.commCompRefDb, -12)
        commCompRate = v(.commCompRate, 0.5); commCompAttackSec = v(.commCompAttackSec, 0.005)
        commCompReleaseSec = v(.commCompReleaseSec, 0.1)
        commNoiseGateOn = v(.commNoiseGateOn, false); commNoiseGateThrDb = v(.commNoiseGateThrDb, -50)
        commNoiseGateAttndB = v(.commNoiseGateAttndB, -24)
        commNoiseGateAttackSec = v(.commNoiseGateAttackSec, 0.005)
        commNoiseGateReleaseSec = v(.commNoiseGateReleaseSec, 0.1)
        commAnrOn = v(.commAnrOn, false); commAnrFloor = v(.commAnrFloor, 0.0316)
        commAnrRate = v(.commAnrRate, 1)
    }

    /// Clamps every field to its ABI range and quantizes floats to Float32.
    /// Ranges, array padding/fixes and NaN behavior mirror xyaudio::NormalizeParams().
    func clamped() -> AudioParams {
        func c(_ v: Double, _ lo: Double, _ hi: Double) -> Double {
            let base = v.isFinite ? min(hi, max(lo, v)) : lo
            return Double(Float(base))
        }
        func arr(_ src: [Float], _ count: Int, _ lo: Double, _ hi: Double, pad: Float = 0) -> [Float] {
            var out = Array(src.prefix(count))
            while out.count < count { out.append(pad) }
            return out.map { Float(c(Double($0), lo, hi)) }
        }
        var p = self
        p.version = 2
        p.masterInDb = c(p.masterInDb, -12, 12)
        p.masterOutDb = c(p.masterOutDb, -24, 6)
        p.streamInDb = c(p.streamInDb, -12, 12)
        p.streamOutDb = c(p.streamOutDb, -24, 6)
        p.bassGainDb = c(p.bassGainDb, -12, 15)
        p.bassFreqHz = c(p.bassFreqHz, 30, 300)
        p.bassQOct = c(p.bassQOct, 0.3, 3)
        p.voiceGainDb = c(p.voiceGainDb, -12, 15)
        p.voiceLowHz = c(p.voiceLowHz, 200, 2000)
        p.voiceHighHz = c(p.voiceHighHz, 1000, 8000)
        if p.voiceHighHz <= p.voiceLowHz { p.voiceHighHz = min(p.voiceLowHz + 100, 8000) }
        p.presenceDb = c(p.presenceDb, -6, 12)
        p.trebleGainDb = c(p.trebleGainDb, -12, 15)
        p.trebleFreqHz = c(p.trebleFreqHz, 3000, 12000)
        p.eqBands = arr(p.eqBands, 10, -12, 12)
        p.widthAmount = c(p.widthAmount, 0, 1)
        p.widthLowHz = c(p.widthLowHz, 20, 1000)
        p.widthHighHz = c(p.widthHighHz, 1000, 12000)
        if p.widthHighHz <= p.widthLowHz { p.widthHighHz = min(p.widthLowHz + 100, 12000) }
        p.upmixAmount = c(p.upmixAmount, 0, 1)
        p.surroundAmount = c(p.surroundAmount, 0, 1)
        p.hp3dAmount = c(p.hp3dAmount, 0, 1)
        p.hp3dFilterId = c(p.hp3dFilterId, 0, 15)
        p.device3DAmount = c(p.device3DAmount, 0, 1)
        p.device3DFilterId = c(p.device3DFilterId, 0, 15)
        p.reverbAmount = c(p.reverbAmount, 0, 1)
        p.reverbFilterId = c(p.reverbFilterId, 0, 15)
        p.reverbDelaySec = c(p.reverbDelaySec, 0, 0.2)
        p.reverbGainFactor = c(p.reverbGainFactor, 0, 2)
        p.compLevel = c(p.compLevel, 0, 2)
        p.compFreqHz = c(p.compFreqHz, 50, 500)
        p.c1ThrDb = c(p.c1ThrDb, -60, 0)
        p.c1RefDb = c(p.c1RefDb, -30, 0)
        p.c1Rate = c(p.c1Rate, 0, 1)
        p.c1ReleaseSec = c(p.c1ReleaseSec, 0.01, 1)
        p.c2ThrDb = c(p.c2ThrDb, -60, 0)
        p.c2RefDb = c(p.c2RefDb, -30, 0)
        p.c2Rate = c(p.c2Rate, 0, 1)
        p.c2ReleaseSec = c(p.c2ReleaseSec, 0.01, 1)
        p.compAttackSec = c(p.compAttackSec, 0.001, 0.5)
        p.compOutGainDb = c(p.compOutGainDb, -12, 12)
        p.attThresholdsFL = arr(p.attThresholdsFL, 12, -60, 0)
        p.attThresholdsFR = arr(p.attThresholdsFR, 12, -60, 0)
        p.attResponseFL = arr(p.attResponseFL, 7, -60, 12)
        p.attResponseFR = arr(p.attResponseFR, 7, -60, 12)
        p.attBiasPercent = c(p.attBiasPercent, 0, 100)
        p.drcThrDb = c(p.drcThrDb, -80, 0)
        p.drcRate = c(p.drcRate, 0, 1)
        p.drcOutDb = c(p.drcOutDb, -12, 12)
        p.drcAttackSec = c(p.drcAttackSec, 0.001, 0.5)
        p.drcReleaseSec = c(p.drcReleaseSec, 0.01, 2)
        p.streamLimiterThrDb = c(p.streamLimiterThrDb, -12, 0)
        p.limiterThrDb = c(p.limiterThrDb, -12, 0)
        p.limiterReleaseSec = c(p.limiterReleaseSec, 0.01, 1)
        p.deviceEqBands = arr(p.deviceEqBands, 10, -12, 12)
        p.corrLowFreqHz = c(p.corrLowFreqHz, 20, 500)
        p.corrLowGainDb = c(p.corrLowGainDb, -12, 12)
        p.corrPeakFreqHz = c(p.corrPeakFreqHz, 200, 8000)
        p.corrPeakGainDb = c(p.corrPeakGainDb, -12, 12)
        p.corrPeakQ = c(p.corrPeakQ, 0.3, 5)
        p.corrHighFreqHz = c(p.corrHighFreqHz, 2000, 16000)
        p.corrHighGainDb = c(p.corrHighGainDb, -12, 12)
        p.mbBandNbr = c(p.mbBandNbr, 2, 4)
        p.mbFreq1 = c(p.mbFreq1, 40, 400)
        p.mbFreq2 = c(p.mbFreq2, 200, 2000)
        p.mbFreq3 = c(p.mbFreq3, 1000, 8000)
        if p.mbFreq2 <= p.mbFreq1 { p.mbFreq2 = min(p.mbFreq1 + 50, 2000) }
        if p.mbFreq3 <= p.mbFreq2 { p.mbFreq3 = min(p.mbFreq2 + 100, 8000) }
        p.mbOutDb1 = c(p.mbOutDb1, -12, 12)
        p.mbOutDb2 = c(p.mbOutDb2, -12, 12)
        p.mbOutDb3 = c(p.mbOutDb3, -12, 12)
        p.mbOutDb4 = c(p.mbOutDb4, -12, 12)
        p.bassEnhFilterType = c(p.bassEnhFilterType, 0, 1)
        p.bassEnhFreqMaxHz = c(p.bassEnhFreqMaxHz, 30, 200)
        p.bassEnhFreqThreshHz = c(p.bassEnhFreqThreshHz, 80, 400)
        p.bassEnhGainMaxDb = c(p.bassEnhGainMaxDb, 0, 15)
        p.bassEnhThreshDb = c(p.bassEnhThreshDb, -60, 0)
        p.bassEnhQ = c(p.bassEnhQ, 0.3, 3)
        p.clipperThreshold = c(p.clipperThreshold, 0.5, 1)
        p.volumeBoostGainDb = c(p.volumeBoostGainDb, -12, 12)
        p.renderVolumeSupportDb = c(p.renderVolumeSupportDb, -24, 12)
        p.renderAnrFloor = c(p.renderAnrFloor, 0.001, 0.2)
        p.renderAnrRate = c(p.renderAnrRate, 0, 1)
        p.captureEqBands = arr(p.captureEqBands, 10, -12, 12)
        p.captureCompLevel = c(p.captureCompLevel, 0, 2)
        p.captureCompThrDb = c(p.captureCompThrDb, -60, 0)
        p.captureCompRefDb = c(p.captureCompRefDb, -30, 0)
        p.captureCompRate = c(p.captureCompRate, 0, 1)
        p.captureCompAttackSec = c(p.captureCompAttackSec, 0.001, 0.5)
        p.captureCompReleaseSec = c(p.captureCompReleaseSec, 0.01, 1)
        p.captureAnrFloor = c(p.captureAnrFloor, 0.001, 0.2)
        p.captureAnrRate = c(p.captureAnrRate, 0, 1)
        p.noiseGateThrDb = c(p.noiseGateThrDb, -80, 0)
        p.noiseGateAttndB = c(p.noiseGateAttndB, -60, 0)
        p.noiseGateAttackSec = c(p.noiseGateAttackSec, 0.001, 0.5)
        p.noiseGateReleaseSec = c(p.noiseGateReleaseSec, 0.01, 2)
        p.commInDb = c(p.commInDb, -12, 12)
        p.commOutDb = c(p.commOutDb, -24, 6)
        var fb = Array(p.commFilterBandsOn.prefix(5))
        while fb.count < 5 { fb.append(false) }
        p.commFilterBandsOn = fb
        p.commFilterFreqHz = arr(p.commFilterFreqHz, 5, 40, 16000)
        p.commFilterGainDb = arr(p.commFilterGainDb, 5, -12, 12)
        p.commFilterQ = arr(p.commFilterQ, 5, 0.3, 5)
        p.commCompLevel = c(p.commCompLevel, 0, 2)
        p.commCompThrDb = c(p.commCompThrDb, -60, 0)
        p.commCompRefDb = c(p.commCompRefDb, -30, 0)
        p.commCompRate = c(p.commCompRate, 0, 1)
        p.commCompAttackSec = c(p.commCompAttackSec, 0.001, 0.5)
        p.commCompReleaseSec = c(p.commCompReleaseSec, 0.01, 1)
        p.commNoiseGateThrDb = c(p.commNoiseGateThrDb, -80, 0)
        p.commNoiseGateAttndB = c(p.commNoiseGateAttndB, -60, 0)
        p.commNoiseGateAttackSec = c(p.commNoiseGateAttackSec, 0.001, 0.5)
        p.commNoiseGateReleaseSec = c(p.commNoiseGateReleaseSec, 0.01, 2)
        p.commAnrFloor = c(p.commAnrFloor, 0.001, 0.2)
        p.commAnrRate = c(p.commAnrRate, 0, 1)
        return p
    }

    // Factory presets mirror R64/audio/hal/factory_params.hpp (HAL 1.3).
    static func factory(forMode mode: Int) -> AudioParams {
        var p = AudioParams()
        p.version = 2
        p.bassOn = true; p.bassGainDb = 6; p.bassFreqHz = 250; p.bassQOct = 0.707
        p.voiceOn = true; p.voiceGainDb = 4; p.voiceLowHz = 500; p.voiceHighHz = 4000
        p.presenceDb = 0
        p.trebleOn = true; p.trebleGainDb = 4; p.trebleFreqHz = 8000
        p.eqOn = true; p.eqBands = Array(repeating: 0, count: 10)
        p.widthOn = false; p.widthAmount = 0.5; p.widthLowHz = 200; p.widthHighHz = 4000
        p.upmixOn = false; p.upmixAmount = 0.5
        p.surroundOn = false; p.surroundAmount = 0.5
        p.hp3dOn = false; p.hp3dAmount = 0.5; p.hp3dFilterId = 0
        p.device3DOn = false; p.device3DAmount = 0.5; p.device3DFilterId = 1
        p.reverbOn = false; p.reverbAmount = 0.316228
        p.reverbFilterId = 0; p.reverbDelaySec = 0; p.reverbGainFactor = 1
        p.compOn = false; p.compLevel = 1; p.compFreqHz = 200
        p.c1ThrDb = -36; p.c1RefDb = -12; p.c1Rate = 0.5; p.c1ReleaseSec = 0.15
        p.c2ThrDb = -36; p.c2RefDb = -12; p.c2Rate = 0.5; p.c2ReleaseSec = 0.05
        p.compAttackSec = 0.005; p.compOutGainDb = 0
        p.attOn = true
        p.attThresholdsFL = [0, -2, -12, -15, -25, -25, -19, -19, -19, -13, -3, 0]
        p.attThresholdsFR = p.attThresholdsFL
        p.attResponseFL = [-26.039124, -30.829781, -31.811844, -29.527506, -30.013275, -30.977524, -32.769974]
        p.attResponseFR = [-25.887238, -29.524450, -28.568857, -26.220560, -26.261875, -29.034369, -32.646328]
        p.attBiasPercent = 13; p.attStereoReduction = true; p.attSmartness = false
        p.drcOn = true; p.drcThrDb = -70; p.drcRate = 0.97; p.drcOutDb = 1
        p.drcAttackSec = 0.005; p.drcReleaseSec = 0.1
        p.streamLimiterOn = false; p.streamLimiterThrDb = -1
        p.limiterOn = true; p.limiterThrDb = -1; p.limiterReleaseSec = 0.05
        p.firOn = true
        p.captureAnrFloor = 0.0316; p.captureAnrRate = 1
        switch mode {
        case 1: // Movie
            p.bassGainDb = 4
            p.trebleOn = false; p.trebleGainDb = 0
            p.voiceGainDb = 6
            p.widthOn = true; p.upmixOn = true; p.surroundOn = true
            p.reverbOn = true; p.compOn = true
        case 2: // Gaming
            p.bassGainDb = 4
            p.trebleGainDb = 3
            p.voiceGainDb = 6
            p.widthOn = true; p.upmixOn = true; p.surroundOn = true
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
    static let attenuatorResponseFL: [Float] = [-26.039124, -30.829781, -31.811844, -29.527506, -30.013275, -30.977524, -32.769974]
    static let attenuatorResponseFR: [Float] = [-25.887238, -29.524450, -28.568857, -26.220560, -26.261875, -29.034369, -32.646328]

    // Global configuration (capture DSP engine exists; HAL tap is render-only, captureRoute=0).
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
    var paramsSchema: Int?
    var captureEngine: Bool?
    var captureRoute: Bool?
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

/// Per-application profile mapping (bundle identifier -> mode 0..3) and the
/// dynamic switch toggle. Pure Foundation so offline tests can exercise it;
/// SpeakerController observes NSWorkspace activation and applies the mapping.
enum AppProfileStore {
    static let autoKey = "speaker.appProfiles.auto"
    static let mapKey = "speaker.appProfiles.map"

    static var autoSwitchEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: autoKey) }
        set { UserDefaults.standard.set(newValue, forKey: autoKey) }
    }

    static func loadRules() -> [String: Int] {
        guard let data = UserDefaults.standard.data(forKey: mapKey),
              let raw = try? JSONDecoder().decode([String: Int].self, from: data) else { return [:] }
        return raw.filter { (0...3).contains($0.value) }
    }

    private static func saveRules(_ rules: [String: Int]) {
        if let data = try? JSONEncoder().encode(rules) {
            UserDefaults.standard.set(data, forKey: mapKey)
        }
    }

    static func mode(forBundleID id: String) -> Int? {
        guard !id.isEmpty else { return nil }
        return loadRules()[id]
    }

    static func setMode(_ mode: Int?, forBundleID id: String) {
        guard !id.isEmpty else { return }
        var rules = loadRules()
        if let mode, (0...3).contains(mode) { rules[id] = mode } else { rules.removeValue(forKey: id) }
        saveRules(rules)
    }

    static func clear() {
        UserDefaults.standard.removeObject(forKey: mapKey)
    }

    static var count: Int { loadRules().count }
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
            paramsClamped: boolValue(["paramsClamped"]),
            paramsSchema: int64Value(["paramsSchema"]).map { Int($0) },
            captureEngine: boolValue(["captureEngine"]),
            captureRoute: boolValue(["captureRoute"]))
    }
}
