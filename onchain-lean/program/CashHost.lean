import CashScalar
import Venue.Cross

namespace Program.CashHost
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents GovernInput GovernCheck CashAccountsRead CashEntry CashDecoded CashPlan CashReload CashRoute CashReturn CashEffects CashPacket CpiInvokeAuto CashStage CashSPL CashScalar

/-! Match the full nine-account host receipt. The direct profile
excludes an occupied withdrawal. On this profile a failed base
parse also fails before collection in the cross dispatcher. -/
def host (slot : Ptr) (b : Balances) (c : Call) : Response :=
  ⟨CashEntry.token b c.amount c.signer.isSome,some slot⟩

def Valid (r : Runtime) (y : Rows) (n slot : Ptr) (w : Bool) (b : Balances) :=
  Records y ∧ CashAccounts.authorized r (context y) ∧ Finished y n w slot b

def run (r : Runtime) (y : Rows) (ix : Bytes) (slot : Ptr) :=
  CashWire.run r ix (rows y) (host slot (balances y))

def log (y : Rows) (n slot : Ptr) (w : Bool) (b : Balances) :=
  CashWire.movement (event (context y) slot n w b)

def receipt (y : Rows) (n slot : Ptr) (w : Bool) (b : Balances) : Report :=
  ⟨CashWire.apply (rows y) b, some (CashEntry.request (context y) n w), some (log y n slot w b)⟩

variable {ix : Bytes} {y : Rows} {r : Runtime} {slot n : Ptr} {w : Bool} {b : Balances}

theorem parsed (req : CashDecoded.request ix w) (y : Rows)
    (direct : CashWitness.Direct y.m w) (i : CashWire.Input) :
    CashWire.parse ix (rows y) = some i ↔ Records y ∧ input y ix w = i := by
  have good : (w && true) = true → Clear y.m := by simpa [CashWitness.Direct] using direct
  rw [CashWire.parse,CashDecoded.parse req,and_iff_right good]

theorem outcome (r : Runtime) (y : Rows) (n slot z : Ptr) (w : Bool) (b : Balances) :
    CashEntry.execute r (context y) (balances y) n w (host slot (balances y)) = some (b,z) ↔
    CashAccounts.authorized r (context y) ∧ Finished y n w slot b ∧ z = slot := by
  have eq : (fun _ : Unit => host slot (balances y) (CashEntry.request (context y) n w)) =
      (fun _ : Unit => (⟨CashEntry.token (balances y) n w,some slot⟩ : Response)) := by cases w <;> rfl
  simp only [CashEntry.execute,eq]
  split
  · rename_i h
    have auth := (CashAccounts.check_iff _ _).mp h
    simp only [auth,true_and,Finished,CashEntry.finish_iff,Option.some.injEq]
    grind
  · rename_i h
    simp [← CashAccounts.check_iff,h]

theorem output (req : CashDecoded.request ix w) (direct : CashWitness.Direct y.m w)
    (v : Valid r y (amount ix) slot w b) :
    run r y ix slot = receipt y (amount ix) slot w b := by
  have parse := (parsed req y direct _).mpr ⟨v.1,rfl⟩
  exact CashWire.outputs parse ((outcome r y (amount ix) slot slot w b).mpr ⟨v.2.1,v.2.2,rfl⟩)

theorem accepted (req : CashDecoded.request ix w) (r : Runtime) (y : Rows) (slot : Ptr)
    (direct : CashWitness.Direct y.m w) :
    (run r y ix slot).log.isSome = true ↔ ∃ out, Valid r y (amount ix) slot w out := by
  constructor
  · unfold run CashWire.run
    cases hp : CashWire.parse ix (rows y) with
    | none => simp
    | some i =>
      obtain ⟨record,rfl⟩ := (parsed req y direct i).mp hp
      simp only [input]
      split
      · simp
      · rename_i out z ok
        obtain ⟨auth,done,_⟩ := (outcome r y (amount ix) slot z w out).mp ok
        exact fun _ => ⟨_,record,auth,done⟩
  · rintro ⟨b,h⟩
    rw [output req direct h]
    rfl

theorem dispatch (req : CashDecoded.request ix w) (r : Runtime) (y : Rows) (slot : Ptr)
    (direct : CashWitness.Direct y.m w)
    (dir : RiskWire.Directory) (now : RiskWire.Clock) :
    Cross.dispatch r dir now ix (rows y) (host slot) =
      ⟨(run r y ix slot).post,(run r y ix slot).call,(run r y ix slot).log.toList⟩ := by
  have take : (rows y).take 9 = rows y := rfl
  simp only [Cross.dispatch,take]
  cases hp : CashWire.parse ix (rows y) with
  | some i =>
    obtain ⟨_,rfl⟩ := (parsed req y direct i).mp hp
    rfl
  | none =>
    have fail : parseBase ix (rows y) false = none := by
      cases h : parseBase ix (rows y) false with
      | none => rfl
      | some i =>
        obtain ⟨rec,_,rfl⟩ := (CashDecoded.parse req y false i).mp h
        rw [(parsed req y direct _).mpr ⟨rec,rfl⟩] at hp
        contradiction
    simp only [Cross.run,take,fail,run,CashWire.run,hp]
    rfl

end Program.CashHost
