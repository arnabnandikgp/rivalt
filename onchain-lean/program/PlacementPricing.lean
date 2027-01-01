import PlacementGateTerms

namespace Program.PlacementPricing
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlacementArea (Space)
open PlacementExposure (Reads)
open PlacementDraftCheck (Effort)
open PlacementCostModel (signed)
open PlacementFold (Table)
open PlacementGateTerms (Rows)
open Portfolio (Row quantum)
open PlacementPreview (dimensions reserve)
open CollectSequence (bind refused)
variable {s : SvmState} {p slot a cash frac prior fee q l gen : Ptr}
    {x : Row} {pre post : List Row} {refs : List (Ptr × Ptr)} {buy restricted reduce : Bool}

def price (refs : List (Ptr × Ptr)) (p slot a cash frac prior fee q l gen : Ptr)
    (buy restricted reduce : Bool) : SolanaM Ptr := do
  PlacementGate.check slot cash frac prior q l gen buy reduce
  PlacementPreviewFold.price refs p slot a cash frac prior fee q l buy restricted reduce

def expected (cash frac prior fee q l gen : Ptr) (buy restricted reduce : Bool)
    (pre post : List Row) (x : Row) :=
  reserve cash.toNat frac.toNat prior.toNat pre post x (signed q.toNat buy)
    ((l.toNat : Int)*quantum) fee.toNat gen.toNat restricted reduce

theorem run (h : Space p) (layout : Table s p refs (pre ++ post))
    (data : Reads s p slot a x) (room : 48 ≤ s.stackSp.toNat) (above : s.stackSp.toNat ≤ p.toNat)
    (ok : Rows (pre ++ x::post)) (cash frac prior fee q l gen : Ptr)
    (buy restricted reduce : Bool) :
    ∃ t, Effort s t p ∧ price refs p slot a cash frac prior fee q l gen buy restricted reduce s =
      PlacementBudgetRead.output t (expected cash frac prior fee q l gen buy restricted reduce pre post x) := by
  have old : (s.readU64 (slot+4)).toBitVec.toInt = x.leg.q := by rw [← data.fields.leg];rfl
  have gate := PlacementGateTerms.guard ok s slot cash frac prior q l gen buy reduce
  dsimp only at gate
  rw [old] at gate
  split at gate
  · rename_i ready
    obtain ⟨scope,live,dir⟩ := ready
    have positive : 0 < (gen.toNat : Int) := by omega
    obtain ⟨t,frame,done⟩ := PlacementPreviewFold.run h layout data room above scope dir positive
      (buy := buy) (q := q) (l := l) rfl rfl fee restricted
    rw [price,bind gate]
    exact ⟨t,frame,done⟩
  · rename_i bad
    have declined : expected cash frac prior fee q l gen buy restricted reduce pre post x = none := by
      cases ans : expected cash frac prior fee q l gen buy restricted reduce pre post x with
      | none => rfl
      | some n =>
        obtain ⟨scope,_,dir,live,_⟩ := PlacementFunding.decision.mp ans
        exact (bad ⟨scope,by omega,dir⟩).elim
    rw [price,refused gate,declined]
    exact ⟨s,⟨by omega,by omega,fun _ _ => rfl,rfl⟩,rfl⟩

theorem single (h : Space p) (data : Reads s p slot a x)
    (room : 48 ≤ s.stackSp.toNat) (above : s.stackSp.toNat ≤ p.toNat)
    (ok : PlacementPreview.sound x = true) (cash frac prior fee q l gen : Ptr)
    (buy restricted reduce : Bool) :
    ∃ t, Effort s t p ∧ PlacementGate.single p slot a cash frac prior fee q l gen
      buy restricted reduce s =
      PlacementBudgetRead.output t (expected cash frac prior fee q l gen buy restricted reduce [] [] x) := by
  have rows : Rows [x] := ⟨by simp,rfl,by simp [ok]⟩
  have eq := run (pre:=[]) (post:=[]) h Table.empty data room above rows
    cash frac prior fee q l gen buy restricted reduce
  simpa only [price,PlacementGate.single,PlacementPreviewFold.price,PlacementFold.price,
    PlacementFold.scan,GovernRole.assoc] using eq

end Program.PlacementPricing
