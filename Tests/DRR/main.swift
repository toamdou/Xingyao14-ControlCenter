import Foundation
var count = 0
for want in [true,false] {
    var r = DRRConfirmation(want, at:64)
    func result(_ now:Double, _ held:Bool, _ value:Int?, _ auto:Int?=1, _ hz:Int?=0, _ disabled:Bool=false, _ replaced:Bool=false) -> DRRConfirmation.Phase {
        count += 1
        return r.check(now:now,pending:held,disabled:disabled,saved:want != replaced ? "1":"0",enabled:value,automatic:auto,overrideHz:hz)
    }
    let target = want ? 1:0
    for sec in 64...117 { precondition(result(Double(sec),true,1-target) == .boot) }
    precondition(result(118,false,1-target) == .waiting)
    precondition(result(122,false,target) == .confirmed)
    precondition(result(123,false,target,1,0,true) == .blocked)
    precondition(result(124,false,target,1,0,false,true) == .replaced)
    precondition(result(125,false,target,0,60) == (want ? .waiting:.confirmed))
    precondition(result(138,false,nil) == .expired)
    precondition(result(139,true,nil) == .boot)
    precondition(result(155,false,nil) == .waiting)
    precondition(result(364,true,nil) == .expired)
    precondition(result(70,false,target) == .boot)
}
print(count,"DRR checks passed")
