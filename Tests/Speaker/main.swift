import Foundation
// Opt in only on a quiet test machine. The probe temporarily changes live speaker modes.
func test() throws {
 guard CommandLine.arguments.dropFirst().elementsEqual(["--live"]) else {print("requires --live");exit(2)}
 guard let id = AudioHALClient.findDevice(), AudioHALClient.readStatus(device:id)?.enabled == false else { print("active, skipped");exit(2) }
 let c = SpeakerController()
 defer { c.select(-1); print("restored",AudioHALClient.readStatus(device:id)?.enabled == false) }
 c.poll()
 func check(_ b:Bool, _ message:String) throws { if !b { throw NSError(domain:message,code:1) } }
 try check(c.available,"not available")
 var previous:Int64 = AudioHALClient.readStatus(device:id)?.engineFrames ?? 0
 for i in 0...3 {
  c.select(i); try check(c.mode == i && c.failure == nil,"mode")
  c.reset()
  for j in 0...14 { c.edit { $0.masterOutDb = -Double(j); $0.bassGainDb = Double(i); $0.eqBands[3] = -Float(i+1) } }
  RunLoop.main.run(until:Date().addingTimeInterval(0.16))
  let read = AudioHALClient.readParams(device:id)
  try check(read == c.params && read?.masterOutDb == -14 && read?.eqBands[3] == -Float(i+1),"param")
  let s=AudioHALClient.readStatus(device:id)!
  print(i,s.route!,s.engineFrames! - previous)
  try check(s.mode==i && s.enabled == true && s.ready && s.engineFrames! > previous,"engine")
  previous=s.engineFrames!
 }
 for i in 0...3 { c.select(i);try check(c.params.bassGainDb == Double(i),"profile");c.reset();try check(AudioHALClient.readParams(device:id) == .factory(forMode:i),"reset") }
 c.edit { $0.voiceGainDb = 2 };c.select(0);c.select(3);try check(c.params.voiceGainDb==2,"flush before switch");c.reset()
 print("PASS")
}
do { try test() } catch {print(error);exit(1)}
