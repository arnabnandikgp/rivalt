import MakerInitClock

namespace Program.MakerConfigure
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerInitRule GovernInput
variable {s t u w : SvmState} {owner book price ix buf : Ptr} {rt : MakerInitRule.Runtime}
    {who b a : Raw} {msg : Bytes} {bb pb : UInt8}

open MakerInitClock (Ready)
open MakerClock (bind stamp)

def keys (msg : Bytes) :=
  decide (Wire.read msg 8 32 ≠ 0) && decide (Wire.read msg 40 32 ≠ 0) &&
    decide (Wire.read msg 72 32 ≠ 0)

def fault (rt : MakerInitRule.Runtime) (msg : Bytes) : Option Ptr :=
  if !keys msg then some 6001
  else if !MakerShapeCheck.shape msg 108 then some 6004
  else if !MakerInitClock.current rt msg then some 6002 else none

theorem valid (width : 577 ≤ msg.length) (tag : msg.take 8 = MakerInitRule.selector) :
    fault rt msg = none ↔ MakerInitRule.terms rt msg = true := by
  have good : fault rt msg = none ↔ keys msg && MakerShapeCheck.shape msg 108 &&
      MakerInitClock.current rt msg := by
    unfold fault
    cases keys msg <;> cases MakerShapeCheck.shape msg 108 <;>
      cases MakerInitClock.current rt msg <;> decide
  rw [good]
  simp [keys,MakerInitRule.terms,MakerInitClock.current,tag,width]

def tailStep (owner book price ix : Ptr) (bb pb : UInt8) : SolanaM Unit := do
  MakerCurve.updater (ix+537) (← loadU64 ix 569)
  MakerInit.write owner book price ix bb pb

theorem last (h : Ready s ix rt msg) :
    tailStep owner book price ix bb pb s =
      if MakerInitClock.current rt msg then MakerInit.write owner book price ix bb pb (stamp s)
      else .err 6002 (stamp s) := by
  have expiry : loadU64 ix 569 s = .ok (s.readU64 (ix+569)) s := rfl
  rw [tailStep,bind expiry]
  simp only [Bind.bind,SolanaM.bind,(MakerInitClock.updater h).1]
  cases MakerInitClock.current rt msg <;> rfl

theorem first (h : Ready s ix rt msg) :
    MakerInit.configure owner book price ix bb pb s = (do
      SolanaM.require (keys msg) 6001
      MakerCurve.validate (ix+108)
      tailStep owner book price ix bb pb : SolanaM Unit) s := by
  have size := h.width
  have one := FundReportInput.nonzero h.image 8 (by omega)
  have two := FundReportInput.nonzero h.image 40 (by omega)
  have three := FundReportInput.nonzero h.image 72 (by omega)
  change Create.nonzero (ix+8) _ = _ at one
  change Create.nonzero (ix+40) _ = _ at two
  change Create.nonzero (ix+72) _ = _ at three
  rw [MakerInit.configure,bind one,bind two,bind three]
  rfl

theorem complete (h : Ready s ix rt msg) :
    MakerInit.configure owner book price ix bb pb s =
      match fault rt msg with
      | none => MakerInit.write owner book price ix bb pb (stamp s)
      | some code => .err code (if code == 6002 then stamp s else s) := by
  rw [first h,fault]
  cases key : keys msg
  · rfl
  have size := h.width
  have passes : SolanaM.require true 6001 s = .ok () s := rfl
  rw [bind passes]
  have sh := MakerShapeFull.complete (k := 108) h.image (by omega)
  rw [← MakerShapeCheck.valid] at sh
  change MakerLadderStep.Checked s (MakerCurve.validate (ix+108) s) _ at sh
  rcases sh with ⟨ok,run⟩ | ⟨bad,run⟩
  · rw [bind run,last h,ok]
    cases MakerInitClock.current rt msg <;> rfl
  · rw [Bool.eq_false_iff.mpr bad]
    simp only [Bind.bind,SolanaM.bind,run]
    rfl

end Program.MakerConfigure
