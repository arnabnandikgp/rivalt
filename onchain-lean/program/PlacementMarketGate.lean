import PlacementMarketDraft

namespace Program.PlacementMarketGate
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlacementArea (Space)
open PlacementExposure (Reads)
open PlacementDraftCheck (Effort)
open PlacementCostModel (signed)
open PlacementAppend (Balance)
open PlacementPricing (expected)
open PlacementGateTerms (Rows)
open Portfolio (Row quantum)
open PlacementPreview (dimensions reserve)
open CollectSequence (bind refused)
variable {s : SvmState} {p d slot a cash frac prior fee q l gen : Ptr}
    {x : Row} {pre post : List Row} {buy restricted reduce : Bool}

def price (d p slot a cash frac prior fee q l gen : Ptr)
    (buy restricted reduce : Bool) : SolanaM Ptr := do
  PlacementGate.check slot cash frac prior q l gen buy reduce
  PlacementMarketDraft.draft d p slot a cash frac prior fee q l buy restricted reduce

theorem run (h : Space p) (sep : d.toNat+96 ≤ p.toNat)
    (balance : Balance s p (pre ++ post))
    (data : Reads s p slot a x) (room : 48 ≤ s.stackSp.toNat) (above : s.stackSp.toNat ≤ d.toNat)
    (ok : Rows (pre ++ x::post)) (cash frac prior fee q l gen : Ptr)
    (buy restricted reduce : Bool) :
    ∃ t, Effort s t p ∧ price d p slot a cash frac prior fee q l gen buy restricted reduce s =
      PlacementBudgetRead.output t (expected cash frac prior fee q l gen buy restricted reduce pre post x) := by
  have old : (s.readU64 (slot+4)).toBitVec.toInt = x.leg.q := by rw [← data.fields.leg];rfl
  have gate := PlacementGateTerms.guard ok s slot cash frac prior q l gen buy reduce
  dsimp only at gate
  rw [old] at gate
  split at gate
  · rename_i ready
    obtain ⟨scope,live,dir⟩ := ready
    have positive : 0 < (gen.toNat : Int) := by omega
    obtain ⟨t,frame,done⟩ := PlacementMarketDraft.run h sep balance data room above scope dir positive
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

end Program.PlacementMarketGate
