import Foundation
import CoreAudio
enum AudioHALClient {
 static var live = AudioHALStatus(route:"tap-passthrough",frames:0,sampleRate:48000,mode:-1,enabled:false,engineFrames:0,tapActive:true,badFormat:false,firLoaded:true,firActive:false)
 static var params = AudioParams.factory(forMode:0)
 static var missing=false, reject=false, mismatch=false
 static func findDevice() -> AudioObjectID? {missing ? nil : 1}
 static func readStatus(device:AudioObjectID) -> AudioHALStatus? { live }
 static func speakerReady() -> Bool { true }
 static func setMode(_ m:Int, device:AudioObjectID) -> Bool {live.mode=m;return true}
 static func setEnabled(_ on:Bool,device:AudioObjectID)->Bool{live.enabled=on; live.route=on ? "processing" : "tap-passthrough";live.firActive=on && (live.firLoaded != false);return true}
 static func setParams(_ p:AudioParams,device:AudioObjectID)->Bool {if reject{return false};params=p;return true}
 static func readParams(device:AudioObjectID)->AudioParams? {mismatch ? nil : params}
 struct SpeakerOutputState: Equatable { var volume: Double?; var muted: Bool? }
 static var output = SpeakerOutputState(volume: 0.5, muted: false)
 static func readSpeakerOutput() -> SpeakerOutputState? { output }
 static func setSpeakerOutputVolume(_ value: Double) -> Double? { output.volume = value; return output.volume }
 static func setSpeakerOutputMuted(_ muted: Bool) -> Bool? { output.muted = muted; return output.muted }
}

func q(_ x: Double) -> Bool { x == Double(Float(x)) }
func f(_ x: Double) -> Double { Double(Float(x)) }

// Shared clamp/ordering contract + UWP presets/evidence constants.
var probe = AudioParams.factory(forMode: 0)
probe.masterOutDb = 99; probe.c1RefDb = -60; probe.c2RefDb = 5
probe.voiceLowHz = 1500; probe.voiceHighHz = 1000
probe.widthLowHz = 1000; probe.widthHighHz = 500
probe.streamInDb = 99; probe.streamOutDb = -99
probe.eqBands[0] = 99
probe.attThresholdsFL[0] = 99; probe.attThresholdsFL[1] = -99
probe.attResponseFR[1] = 99; probe.attBiasPercent = 200
probe.hp3dFilterId = 99; probe.device3DFilterId = -2; probe.reverbFilterId = 20
probe.reverbDelaySec = 1; probe.reverbGainFactor = 5; probe.corrPeakQ = 0
probe.mbBandNbr = 9; probe.mbFreq1 = 500; probe.mbFreq2 = 50; probe.mbFreq3 = 100
probe.clipperThreshold = 0.1; probe.volumeBoostGainDb = 99
probe.renderVolumeSupportDb = 99; probe.renderAnrFloor = 0
probe.captureEqBands[2] = 99; probe.noiseGateReleaseSec = 0
probe.commFilterFreqHz[0] = 1; probe.commFilterGainDb[1] = -99; probe.commFilterQ[2] = 0
probe.commCompRate = 5; probe.drcAttackSec = 0; probe.drcReleaseSec = 99
probe.limiterReleaseSec = 0; probe.streamLimiterThrDb = -99
let norm = probe.clamped()
precondition(norm.version == 2 && norm.masterOutDb == 6 && norm.c1RefDb == -30 && norm.c2RefDb == 0)
precondition(norm.streamInDb == 12 && norm.streamOutDb == -24)
precondition(norm.voiceLowHz == 1500 && norm.voiceHighHz == 1600)
precondition(norm.widthLowHz == 1000 && norm.widthHighHz == 1100)
precondition(norm.eqBands[0] == 12)
precondition(norm.attThresholdsFL[0] == 0 && norm.attThresholdsFL[1] == -60 && norm.attResponseFR[1] == 12 && norm.attBiasPercent == 100)
precondition(norm.hp3dFilterId == 15 && norm.device3DFilterId == 0 && norm.reverbFilterId == 15 && norm.reverbDelaySec == f(0.2) && norm.reverbGainFactor == 2)
precondition(norm.corrPeakQ == f(0.3) && norm.mbBandNbr == 4 && norm.mbFreq1 == 400 && norm.mbFreq2 == 450 && norm.mbFreq3 == 1000)
precondition(norm.clipperThreshold == 0.5 && norm.volumeBoostGainDb == 12 && norm.renderVolumeSupportDb == 12 && norm.renderAnrFloor == f(0.001))
precondition(norm.captureEqBands[2] == 12 && norm.noiseGateReleaseSec == f(0.01))
precondition(norm.commFilterFreqHz[0] == 40 && norm.commFilterGainDb[1] == -12 && norm.commFilterQ[2] == 0.3 && norm.commCompRate == 1)
precondition(norm.drcAttackSec == f(0.001) && norm.drcReleaseSec == 2 && norm.limiterReleaseSec == f(0.01) && norm.streamLimiterThrDb == -12)
precondition(q(norm.masterInDb) && q(norm.bassQOct) && q(norm.presenceDb) && q(norm.reverbAmount) && q(norm.drcRate))
// Factory presets carry the full schema-2 values (DRC on, 12+7 arrays, spatial flags).
let fac = AudioParams.factory(forMode: 1)
precondition(fac.version == 2 && fac.drcOn && fac.drcRate == f(0.97) && fac.upmixOn && fac.widthOn && fac.surroundOn && fac.reverbOn && fac.compOn)
precondition(fac.attThresholdsFL.count == 12 && fac.attThresholdsFL[4] == -25 && fac.attResponseFL[6] == Float(-32.769974) && fac.attResponseFR[0] == Float(-25.887238))
precondition(!fac.hp3dOn && !fac.device3DOn && fac.device3DFilterId == 1 && !fac.captureOn && !fac.commOn && fac.streamInDb == 0 && fac.masterInDb == 0)
// Legacy schema-1 decoding: missing fields default neutrally, old attThrDb ignored.
let legacy = try! JSONDecoder().decode(AudioParams.self, from: Data(#"{"version":1,"bassOn":true,"attThrDb":-12}"#.utf8))
precondition(legacy.version == 1 && legacy.bassOn && !legacy.attOn && legacy.attThresholdsFL.count == 12 && legacy.attThresholdsFL[4] == -25 && legacy.attResponseFL[0] == Float(-26.039124) && !legacy.drcOn)
let migrated = legacy.clamped()
precondition(migrated.version == 2 && migrated.bassOn && !migrated.drcOn && migrated.commFilterBandsOn.count == 5)
precondition(BuiltInEQPresets.all.count == 17)
precondition(BuiltInEQPresets.presets(forMode: 0).count == 5)
precondition(BuiltInEQPresets.presets(forMode: 1).count == 3)
precondition(BuiltInEQPresets.presets(forMode: 2).count == 5)
precondition(BuiltInEQPresets.presets(forMode: 3).count == 4)
let fps = BuiltInEQPresets.presets(forMode: 2).first { $0.name == "FPS Competition" }!
precondition(BuiltInEQPresets.matching(mode: 2, bands: fps.gains)?.id == fps.id)
precondition(BuiltInEQPresets.matching(mode: 1, bands: fps.gains) == nil)
precondition(AudioProfileFacts.firChannelsIdentical && AudioProfileFacts.drcState == 1 && AudioProfileFacts.upmixState == [0,1,1,0])
precondition(AudioProfileFacts.attenuatorThresholdsFL.count == 12 && AudioProfileFacts.attenuatorResponseFL.count == 7 && AudioProfileFacts.attenuatorResponseFL[0] != AudioProfileFacts.attenuatorResponseFR[0])
precondition(AudioProfileFacts.bassBoostGainDb == [6, 4, 4, 2] && AudioProfileFacts.trebleBoostState == [1, 0, 1, 1] && AudioProfileFacts.voiceBoostGainDb == [4, 6, 6, 8])
precondition(AudioProfileFacts.renderState == 1 && AudioProfileFacts.captureAmbientNoiseReductionFloor == 0.0316 && AudioProfileFacts.captureCompressorLevel == 1.0)
precondition(SpeakerController.pauseMarkerPath == "/Users/Shared/gpu/audio-hal-off")

let c=SpeakerController();c.poll();c.select(0);c.reset();let before=c.params
AudioHALClient.reject=true;c.edit{$0.masterOutDb = -8};c.flush();precondition(c.params==before && c.failure != nil)
AudioHALClient.reject=false;c.select(1);precondition(c.failure==nil && c.mode==1)
AudioHALClient.mismatch=true;c.select(2);precondition(c.failure != nil && c.mode == -1 && AudioHALClient.live.enabled==false)
AudioHALClient.mismatch=false;c.select(0);c.edit{$0.bassGainDb = -3};AudioHALClient.missing=true;c.poll();precondition(!c.available && c.params==before)
AudioHALClient.missing=false;c.poll();c.poll();precondition(c.available && c.message != "音效未生效")
// Silent playback (no frames) is not a stall.
for _ in 1...2 {AudioHALClient.live.frames! += 1024;c.poll()}
precondition(c.message == "音效未生效")
// Third stalled poll auto-bypasses to original audio and preserves the hint.
AudioHALClient.live.frames! += 1024;c.poll()
precondition(c.mode == -1 && c.protection != nil && c.message == "已自动旁通原声" && AudioHALClient.live.enabled == false)
AudioHALClient.live.engineFrames! += 1024;c.poll();precondition(c.message != "音效未生效")
// coreaudiod restart / plugin reload: after a disconnect the saved mode is restored automatically.
AudioHALClient.missing = true; c.poll()
AudioHALClient.missing = false
AudioHALClient.live.mode = -1; AudioHALClient.live.enabled = false; AudioHALClient.live.route = "tap-passthrough"
c.poll()
precondition(c.mode == 0 && c.failure == nil && AudioHALClient.live.enabled == true)
// FIR status is surfaced for the device tab.
AudioHALClient.live.firLoaded = false; AudioHALClient.live.firActive = false; c.poll()
precondition(c.hal?.firLoaded == false && c.hal?.firActive == false)
AudioHALClient.live.firLoaded = true; c.poll(); c.select(-1)
// Per-app/dynamic profile store round-trip (rules are pure Foundation).
AppProfileStore.clear(); AppProfileStore.autoSwitchEnabled = false
AppProfileStore.setMode(2, forBundleID: "com.example.game"); AppProfileStore.setMode(1, forBundleID: "com.example.movie")
precondition(AppProfileStore.mode(forBundleID: "com.example.game") == 2 && AppProfileStore.count == 2)
AppProfileStore.setMode(nil, forBundleID: "com.example.game")
precondition(AppProfileStore.mode(forBundleID: "com.example.game") == nil && AppProfileStore.count == 1)
AppProfileStore.clear(); precondition(AppProfileStore.count == 0)
// System output volume/mute act on the real output controls and survive bypass.
c.setOutputVolume(0.8); c.flushOutputVolume(); precondition(c.outputVolume == 0.8)
c.setOutputMuted(true); precondition(c.outputMuted == true); c.setOutputMuted(false); precondition(c.outputMuted == false)
c.poll(); precondition(c.outputAvailable && c.outputVolume == 0.8 && c.outputMuted == false && c.mode == -1)
print("PASS rejected writes, mismatched readback, device loss, silence, DSP stall auto-bypass, coreaudiod restart restore, system volume, schema2 clamp/preset/facts, app profiles")
