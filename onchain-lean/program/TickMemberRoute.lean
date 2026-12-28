import TickMemberClear

namespace Program.TickMemberRoute
open LeanSVM LeanSVM.Verify Venue TickMemberFrame TickMemberFunds TickMemberWeight
open TickMemberClear TickMemberActive TickMemberLive

def branch (dst p r q cash fraction width : Ptr) (orders : UInt32) : SolanaM Unit := do
  if orders != 0 then
    storeU8 dst 0 2
    return ()
  if q == 0 then return ()
  live dst p r q cash fraction width

theorem clearing (dst cash : Ptr) (k : Unit → SolanaM Unit) :
    (clear dst cash >>= k) = (do
      Wide.set dst 0 0
      Wide.set (dst+11) 0 0
      storeU64 dst 75 cash
      k () : SolanaM Unit) := by
  simp only [clear,GovernRole.assoc]

theorem calculation (dst p r q cash fraction width : Ptr) :
    live dst p r q cash fraction width = (do
      Wide.set (dst+27) q (if q >= 0x8000000000000000 then 0xffffffffffffffff else 0)
      let rem ← stackAlloc 16
      Wide.set rem fraction 0
      Wide.product (dst+59) cash 1000000000000
      Wide.add (dst+59) (dst+59) rem
      Wide.sub (dst+43) (p+65) (dst+59)
      Wide.sub (dst+43) (dst+43) r
      Wide.sub (dst+43) (dst+43) (r+16)
      Wide.sub (dst+43) (dst+43) (r+32)
      Tick.locate dst width : SolanaM Unit) := by
  simp only [live,active,calculate,compute,GovernRole.assoc]

theorem parts (dst p r cash width : Ptr) :
    Tick.memberImage dst p r cash width = (do
      let q ← loadU64 p 57
      let fraction ← loadU64 p 149
      SolanaM.require (test cash fraction) 6009
      clear dst cash
      branch dst p r q cash fraction width (← loadU32 p 145) : SolanaM Unit) := by
  simp only [branch,calculation,clearing]
  rfl

variable {s t : SvmState} {dst p r q cash fraction width : Ptr}

theorem invalid (s : SvmState) (dst p r cash width : Ptr)
    (bad : ¬ allowed cash (s.readU64 (p+149))) :
    Tick.memberImage dst p r cash width s = .err 6009 s := by
  have reject : SolanaM.require (test cash (s.readU64 (p+149))) 6009 s = .err 6009 s := by
    rw [Bool.eq_false_iff.mpr (mt (TickMemberFunds.exact ..).mp bad)];rfl
  rw [parts,CollectSequence.bind (show loadU64 p 57 s = .ok (s.readU64 (p+57)) s by rfl),
    CollectSequence.bind (show loadU64 p 149 s = .ok (s.readU64 (p+149)) s by rfl),
    CollectSequence.refused reject]

theorem route (cleared : clear dst cash s = .ok () t)
    (ok : allowed cash fraction) (ld : s.readU64 (p+149) = fraction)
    (qty : s.readU64 (p+57) = q) (orders : t.readU32 (p+145) = s.readU32 (p+145))
    (r width : Ptr) :
    Tick.memberImage dst p r cash width s =
      branch dst p r q cash fraction width (s.readU32 (p+145)) t := by
  have check : SolanaM.require (test cash fraction) 6009 s = .ok () s := by
    rw [(TickMemberFunds.exact ..).mpr ok];rfl
  rw [parts,CollectSequence.bind (show loadU64 p 57 s = .ok q s by rw [← qty];rfl),
    CollectSequence.bind (show loadU64 p 149 s = .ok fraction s by rw [← ld];rfl),
    CollectSequence.bind check,CollectSequence.bind cleared,
    CollectSequence.bind (show loadU32 p 145 t = .ok (s.readU32 (p+145)) t by rw [← orders];rfl)]

end Program.TickMemberRoute
