import Foundation
import CoreAudio
enum AudioHALClient {
 static var live = AudioHALStatus(route:"tap-passthrough",frames:0,sampleRate:48000,mode:-1,enabled:false,engineFrames:0,tapActive:true,badFormat:false)
 static var params = AudioParams.factory(forMode:0)
 static var missing=false, reject=false, mismatch=false
 static func findDevice() -> AudioObjectID? {missing ? nil : 1}
 static func readStatus(device:AudioObjectID) -> AudioHALStatus? { live }
 static func speakerReady() -> Bool { true }
 static func setMode(_ m:Int, device:AudioObjectID) -> Bool {live.mode=m;return true}
 static func setEnabled(_ on:Bool,device:AudioObjectID)->Bool{live.enabled=on; live.route=on ? "processing" : "tap-passthrough";return true}
 static func setParams(_ p:AudioParams,device:AudioObjectID)->Bool {if reject{return false};params=p;return true}
 static func readParams(device:AudioObjectID)->AudioParams? {mismatch ? nil : params}
}
let c=SpeakerController();c.poll();c.select(0);c.reset();let before=c.params
AudioHALClient.reject=true;c.edit{$0.masterOutDb = -8};c.flush();precondition(c.params==before && c.failure != nil)
AudioHALClient.reject=false;c.select(1);precondition(c.failure==nil && c.mode==1)
AudioHALClient.mismatch=true;c.select(2);precondition(c.failure != nil && c.mode == -1 && AudioHALClient.live.enabled==false)
AudioHALClient.mismatch=false;c.select(0);c.edit{$0.bassGainDb = -3};AudioHALClient.missing=true;c.poll();precondition(!c.available && c.params==before)
AudioHALClient.missing=false;c.poll();c.poll();precondition(c.available && c.message != "音效未生效")
for _ in 1...3 {AudioHALClient.live.frames!+=1024;c.poll()};precondition(c.message=="音效未生效")
AudioHALClient.live.engineFrames!+=1024;c.poll();precondition(c.message != "音效未生效");c.select(-1)
print("PASS rejected writes, mismatched readback, device loss, silence, DSP stall and recovery")
