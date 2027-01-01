import CancelTogetherCross

namespace Program.CancelTogetherDecision
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open CancelGateInput (rows)
open CancelIsolatedIndex (count Original)
open CancelEntryReached (Reached)
open CancelWalkBank (Tail)
open CancelWalkSigned (required Service)
open CancelChooseAuth (Gate)
variable {s t u v post : SvmState} {p len height tail : Ptr} {xs : List SerializedAccSpec}
variable {e : Governance.Env} {keys : Nat → Key} {dir : RiskWire.Directory} {map : Nat → RiskWire.Keys}
variable {corrected packed : Bool} {rt : StartRule.Runtime} {supplyFn : Ptr → RiskWire.Keys}

open CancelTogetherRule (policy)
open CancelChooseSlot (Permitted)

/-- Each margin mode uses its own address and scratch assumptions.
The cross suffix is consulted only for a reached keeper check on originals. -/
structure Runtime (s : SvmState) (p len height : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (rt : StartRule.Runtime) (keys : Nat → Key)
    (supplyFn : Ptr → RiskWire.Keys) (dir : RiskWire.Directory) (map : Nat → RiskWire.Keys)
    (corrected : Bool) : Prop where
  bank : CancelGateRaw.Runtime s p xs len e
  time : PlacementBankClock.Runtime s e
  order : CancelChooseAuth.Service s p len height xs e rt
  isolated : byte (rows s p xs).ma 78 = 0 →
    CancelDistinctSigned.Runtime s p len height xs e rt keys supplyFn corrected
  room : byte (rows s p xs).ma 78 ≠ 0 → 4928 ≤ s.stackSp.toNat
  cross : byte (rows s p xs).ma 78 ≠ 0 → ∀ t u tail,
    Reached s t u p len height tail xs e false →
    PlaceIndex.count (rows s p xs).ma ≤ 16 →
    required corrected s u p xs → Original xs → Tail xs keys ∧ Service s u p len xs e dir map

def Accept (s : SvmState) (p len height : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (rt : StartRule.Runtime) (supplyFn : Ptr → RiskWire.Keys)
    (dir : RiskWire.Directory) (map : Nat → RiskWire.Keys) (corrected : Bool) :=
  Original xs ∧ Gate s p len height xs e rt false ∧
  if byte (rows s p xs).ma 78 = 0 then Permitted s p len xs e supplyFn corrected false
  else PlaceIndex.count (rows s p xs).ma ≤ 16 ∧ policy corrected s p len xs e dir map

variable (h : Runtime s p len height xs e rt keys supplyFn dir map corrected)
    (tag : (BankWire.message s p xs len).take 8 = CancelShape.selector false)
include tag

theorem form (gate : Gate s p len height xs e rt packed) : packed = false := by
  have eq := gate.1.1.1.symm.trans tag
  cases packed
  · rfl
  · exact ((by decide : CancelShape.selector true ≠ CancelShape.selector false) eq).elim

include h

theorem decision :
    (∃ post, CancelEntry.run corrected p height s = .ok () post) ↔
      Accept s p len height xs e rt supplyFn dir map corrected := by
  unfold Accept
  by_cases mode : byte (rows s p xs).ma 78 = 0
  · rw [ite_eq_left mode,CancelDistinctSigned.decision (h.isolated mode) mode]
    constructor
    · rintro ⟨orig,b,gate,yes⟩
      have eq := form tag gate
      subst b
      exact ⟨orig,gate,yes⟩
    · exact fun ⟨orig,gate,yes⟩ => ⟨orig,false,gate,yes⟩
  rw [ite_eq_right mode]
  have auth := CancelChooseAuth.handoff (packed:=false) h.bank h.time h.order
  constructor
  · rintro ⟨post,ok⟩
    obtain ⟨b,t,u,tail,got,_⟩ := (CancelEntryReached.success h.bank h.time).mp ok
    have gate := (CancelChooseAuth.handoff h.bank h.time h.order).mp ⟨t,u,tail,got⟩
    have eq := form tag gate
    subst b
    have cap := CancelTogetherBound.bounded h.bank got mode ok
    have svc := h.cross mode t u tail got cap
    obtain ⟨orig,yes⟩ := (CancelAliasSigned.complete h.bank got (h.room mode) cap mode
      (fun n o => (svc n o).1) (fun n o => (svc n o).2)).mp ⟨post,ok⟩
    exact ⟨orig,gate,cap,(CancelTogetherRule.exactRule got).mp yes⟩
  · rintro ⟨orig,gate,cap,yes⟩
    obtain ⟨t,u,tail,got⟩ := auth.mpr gate
    have svc := h.cross mode t u tail got cap
    exact (CancelAliasSigned.complete h.bank got (h.room mode) cap mode
      (fun n o => (svc n o).1) (fun n o => (svc n o).2)).mpr
        ⟨orig,(CancelTogetherRule.exactRule got).mpr yes⟩

theorem refused :
    (∃ code v, CancelEntry.run corrected p height s = .err code v ∧
      OwnerReceipt.visible s (CancelEntry.run corrected p height s) = s) ↔
    ¬ Accept s p len height xs e rt supplyFn dir map corrected := by
  rw [← decision h tag]
  refine ⟨?_,BankShape.rollback⟩
  rintro ⟨_,_,err,_⟩ ⟨_,ok⟩
  rw [err] at ok
  contradiction

end Program.CancelTogetherDecision
