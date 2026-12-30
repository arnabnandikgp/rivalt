import MakerManageClock
import FirmRule

namespace Program.MakerManageCheck
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
open MakerInitRule (part)
open Governance (asBytes)
variable {s t u post : SvmState} {p o a b pid ix clk len count : Ptr}
    {owner ctrl book out : Raw} {msg event : Bytes}
    {xs : List SerializedAccSpec} {keys : Nat → Key} {e : MakerRule.Env}
open MakerManageRule

open MakerManageClock (Ready)
open MakerClock (bind stamp)

def tailStep (a ix n : Ptr) : SolanaM Unit := do
  MakerCurve.updater (ix+445) (← loadU64 ix 477)
  SolanaM.require (n != 0xffffffffffffffff) 6003
  MakerManage.write a ix n

def full (book : Raw) := decide ((word book 182).toNat+1 < 2^64)
def matched (book : Raw) (msg : Bytes) := word book 182 == UInt64.ofNat (Wire.read msg 8 8)

def fault (e : MakerRule.Env) (book : Raw) (msg : Bytes) : Option (Ptr × Bool) :=
  if !matched book msg then some (6003,false)
  else if !MakerShapeCheck.shape msg 16 then some (6004,false)
  else if !updater e msg then some (6002,true)
  else if !full book then some (6003,true) else none

theorem pass : fault e book msg = none ↔ valid e book msg = true := by
  change _ ↔ (matched book msg && MakerShapeCheck.shape msg 16 && updater e msg && full book) = true
  unfold fault
  cases matched book msg <;> cases MakerShapeCheck.shape msg 16 <;>
    cases updater e msg <;> cases full book <;> decide

theorem last (h : Ready s ix e msg) :
    tailStep a ix (word book 182) s =
      if updater e msg then
        if full book then MakerManage.write a ix (word book 182) (stamp s) else .err 6003 (stamp s)
      else .err 6002 (stamp s) := by
  have expiry : loadU64 ix 477 s = .ok (s.readU64 (ix+477)) s := rfl
  have room : (word book 182 != 0xffffffffffffffff) = full book :=
    Bool.eq_iff_iff.mpr (by rw [FirmRule.counter,full,decide_eq_true_eq])
  rw [tailStep,bind expiry,room]
  simp only [Bind.bind,SolanaM.bind,(MakerManageClock.updater h).1]
  cases updater e msg <;> cases full book <;> rfl

theorem first (h : Ready s ix e msg) (image : BytesAt s (data a) book.data)
    (size : 619 ≤ book.data.length) :
    MakerManage.configure a ix s = (do
      SolanaM.require (matched book msg) 6003
      MakerCurve.validate (ix+16)
      tailStep a ix (word book 182) : SolanaM Unit) s := by
  have len := h.width
  have b : loadU64 (AccountView.dataPtr a) 182 s = .ok (word book 182) s := by
    rw [word,← read64 image 182 (by omega),UInt64.ofNat_toNat];rfl
  have m : loadU64 ix 8 s = .ok (UInt64.ofNat (Wire.read msg 8 8)) s := by
    rw [← read64 h.image 8 (by omega),UInt64.ofNat_toNat];rfl
  rw [MakerManage.configure,bind b,bind m]
  rfl

theorem complete (h : Ready s ix e msg) (image : BytesAt s (data a) book.data)
    (size : 619 ≤ book.data.length) :
    MakerManage.configure a ix s =
      match fault e book msg with
      | none => MakerManage.write a ix (word book 182) (stamp s)
      | some (code,used) => .err code (if used then stamp s else s) := by
  rw [first h image size,fault]
  cases matched book msg
  · rfl
  have len := h.width
  have passes : SolanaM.require true 6003 s = .ok () s := rfl
  rw [bind passes]
  have sh := MakerShapeFull.complete (k := 16) h.image (by omega)
  rw [← MakerShapeCheck.valid] at sh
  change MakerLadderStep.Checked s (MakerCurve.validate (ix+16) s) _ at sh
  rcases sh with ⟨ok,run⟩ | ⟨bad,run⟩
  · rw [bind run,last h,ok]
    cases updater e msg <;> cases full book <;> rfl
  · rw [Bool.eq_false_iff.mpr bad]
    simp only [Bind.bind,SolanaM.bind,run]
    rfl

end Program.MakerManageCheck
