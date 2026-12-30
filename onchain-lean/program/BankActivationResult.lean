import BankActivationLimit

namespace Program.BankActivationResult
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire Governance OwnerImage
variable {s t : SvmState} {p clock rev code : Ptr} {a st : Raw} {c : RiskWire.Clock}
open BankActivationClock BankActivationLimit

def outcome (step : SvmStep Unit) : Option Ptr :=
  match step with
  | .err n _ => some n
  | .ok _ _ => none

def counters (rev seq : UInt64) : Option Ptr :=
  if rev.toNat+1 < 2^64 ∧ seq.toNat+1 < 2^64 then none else some 6010

def error (c : RiskWire.Clock) (st a : Raw) (rev : UInt64) :=
  if (byte st 50 = 0 ∨ byte st 50 = 3) ∧ word st 42 = rev then
    (ordinary c a rev).or (counters rev (word a 230))
  else some 6007

theorem ready (h : ActivateOrdinary.Context s p a c) (r : UInt64) :
    outcome (Activate.ordinary p r s) = ordinary c a r := by
  rw [checked h r,ordinary]
  cases profile a r with
  | some => rfl
  | none => cases (window c a).or (bounds a) <;> rfl

theorem full {x : UInt64} : Transfer.next x = none ↔ ¬x.toNat+1 < 2^64 := by
  rw [← BankActivate.successor]
  simp only [← Transfer.next_iff]
  cases Transfer.next x <;> simp

variable {sp ap : Ptr} (h : ActivateWrite.Context s sp ap st a c)
include h

theorem increments (status : (byte st 50 = 0 ∨ byte st 50 = 3) ∧ word st 42 = rev)
    (pass : Activate.ordinary ap rev s = .ok () (ActivateOrdinary.result s)) :
    outcome (Activate.transition sp ap rev s) = counters rev (word a 230) := by
  have clock := (ActivateOrdinary.clock h.ordinary).2.2
  have im := OwnerScratch.keepInput h.status h.above (GovernInput.below clock)
  have risk := OwnerScratch.keepInput h.ordinary.snap h.ordinary.above (GovernInput.below clock)
  have stEq : (ActivateOrdinary.result s).readU64 (sp+42) = s.readU64 (sp+42) :=
    (OwnerRead.wordAt im 42 (by rw [h.size];decide)).trans
      (OwnerRead.wordAt h.status 42 (by rw [h.size];decide)).symm
  have seqEq : (ActivateOrdinary.result s).readU64 (ap+230) = s.readU64 (ap+230) :=
    (OwnerRead.wordAt risk 230 (by rw [h.ordinary.size];decide)).trans
      (OwnerRead.wordAt h.ordinary.snap 230 (by rw [h.ordinary.size];decide)).symm
  have ss := h.status.fits
  have sz := h.ordinary.snap.fits
  rw [h.size] at ss
  rw [h.ordinary.size] at sz
  have current : s.readU64 (ap+230) = word a 230 :=
    OwnerRead.wordAt h.ordinary.snap 230 (by rw [h.ordinary.size];decide)
  rw [ActivateProof.transition s _ sp ap rev ss sz (.inl h.sep) pass stEq seqEq,
    ite_eq_left ((ActivateTransition.status h rev).mpr status),current,counters]
  cases left : Transfer.next rev with
  | none => rw [ite_eq_right (fun test => full.mp left test.1)];rfl
  | some n =>
    have yes := (BankActivate.successor _).mp ⟨n,Transfer.next_iff.mp left⟩
    cases right : Transfer.next (word a 230) with
    | none => rw [ite_eq_right (fun test => full.mp right test.2)];rfl
    | some seq =>
      have more := (BankActivate.successor _).mp ⟨seq,Transfer.next_iff.mp right⟩
      rw [ite_eq_left ⟨yes,more⟩];rfl

theorem transition (rev : Ptr) :
    outcome (Activate.transition sp ap rev s) = error c st a rev := by
  have status := ActivateTransition.status h rev
  unfold error
  by_cases yes : (byte st 50 = 0 ∨ byte st 50 = 3) ∧ word st 42 = rev
  · rw [ite_eq_left yes,← ready h.ordinary rev]
    cases call : Activate.ordinary ap rev s with
    | ok x t =>
      cases x
      have same := ((ActivateOrdinary.checked h.ordinary rev t).mp call).2
      subst t
      exact increments h yes call
    | err code t =>
      simp only [Activate.transition,Bind.bind,SolanaM.bind,loadU8,rawLoadU8,loadU64,rawLoadU64,
        SolanaM.require,status.mpr yes,ite_true,SolanaM.pure,call]
      rfl
  · simp only [Activate.transition,Bind.bind,SolanaM.bind,loadU8,rawLoadU8,loadU64,rawLoadU64,
      SolanaM.require,ite_eq_right (mt status.mp yes),ite_eq_right yes,SolanaM.fail]
    rfl

end Program.BankActivationResult
