import CollectFold
import ActivateWindow

namespace Program.CollectWindow
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage

/-! Withdrawal reads the current clock from the portfolio context
and checks the publication, funding deadline and settlement status. -/
def check (ctx p a : Ptr) : SolanaM Unit := do
  let profile ← loadU8 a 10
  SolanaM.require ((profile == 1 || profile == 2) && (← loadU64 a 230) > 0 &&
    (← loadU64 a 169) == (← loadU64 p 42)) 6018
  let pubSlot ← loadU64 a 119
  let pubTime ← loadU64 a 127
  let height ← loadU64 ctx 40
  let now ← loadU64 ctx 72
  SolanaM.require (pubSlot <= height && height - pubSlot <= 4000 && pubTime <= now &&
    now < 0x8000000000000000 && now - pubTime <= 600) 6018
  let next ← loadU64 a 205
  SolanaM.require (now < next && next < 0x8000000000000000) 6019
  let status ← loadU8 a 213
  SolanaM.require (status <= 2 && (← loadU64 a 214) > 0 &&
    (status == 0 || (← loadU64 a 222) > 0)) 6020

def Current (c : RiskWire.Clock) (st risk : Raw) : Prop :=
  (byte risk 10 = 1 ∨ byte risk 10 = 2) ∧ 0 < word risk 230 ∧ word risk 169 = word st 42 ∧
  RiskWire.live c (Wire.read risk.data 119 8) (RiskWire.signed risk.data 127 8)
    (RiskWire.signed risk.data 205 8) = true ∧ byte risk 213 ≤ 2 ∧ 0 < word risk 214 ∧
    (byte risk 213 = 0 ∨ 0 < word risk 222)

variable {s : SvmState} {ctx p a : Ptr} {st risk : Raw} {c : RiskWire.Clock}

theorem current (si : BytesAt s p st.data) (sl : st.data.length = 51)
    (im : BytesAt s a risk.data) (sz : risk.data.length = 243)
    (clock : ObserveTime.Values s (ctx+40) c) (t : SvmState) :
    check ctx p a s = .ok () t ↔ Current c st risk ∧ t = s := by
  have time : (s.readU64 (ctx+72)).toBitVec.toInt = c.time := by
    simpa only [UInt64.add_assoc,show (40:Ptr)+32 = 72 by decide] using clock.now
  have slot : (s.readU64 (a+119)).toNat = Wire.read risk.data 119 8 := read64 im 119 (by omega)
  have pub : (s.readU64 (a+127)).toBitVec.toInt = RiskWire.signed risk.data 127 8 :=
    OwnerDelegate.signedRead (read64 im 127 (by omega))
  have next : (s.readU64 (a+205)).toBitVec.toInt = RiskWire.signed risk.data 205 8 :=
    OwnerDelegate.signedRead (read64 im 205 (by omega))
  have live := ActivateBounds.live (s.readU64 (ctx+40)) (s.readU64 (ctx+72))
    (s.readU64 (a+119)) (s.readU64 (a+127)) (s.readU64 (a+205))
  rw [clock.slot,time,slot,pub,next,← RiskWire.live_iff] at live
  have flag : s.mem (a+213) = byte risk 213 := AccountImage.asByte im 213 (by omega)
  have kind : s.mem (a+10) = byte risk 10 := AccountImage.asByte im 10 (by omega)
  have seq : s.readU64 (a+230) = word risk 230 := OwnerRead.wordAt im 230 (by omega)
  have rev : s.readU64 (a+169) = word risk 169 := OwnerRead.wordAt im 169 (by omega)
  have state : s.readU64 (p+42) = word st 42 := OwnerRead.wordAt si 42 (by omega)
  have policy : s.readU64 (a+214) = word risk 214 := OwnerRead.wordAt im 214 (by omega)
  have epoch : s.readU64 (a+222) = word risk 222 := OwnerRead.wordAt im 222 (by omega)
  simp [check,bind_ok_iff,require_ok_iff,Current,← live,flag,kind,seq,rev,
    state,policy,epoch,and_assoc]
  grind

end Program.CollectWindow
