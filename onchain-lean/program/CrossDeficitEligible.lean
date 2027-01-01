import CrossDeficitSteps

namespace Program.CrossDeficitEligible
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open Governance (field asBytes)
open AccountView (keyPtr dataPtr)
open StartRule (Runtime)
open OrderRule (Row)
open AdlPermitRule (pda linked current address)
open MarketReservesRule (typed)
open CrossDeficitRule
variable {rt : Runtime} {slot : UInt64} {b : Bundle} {ix : Bytes} {rest : List Row}
    {xs ys : List Item} {x : Item}

open CollectSequence (bind refused)
open PlacementPreview (sound)
open CrossDeficitBalance (Balance)
open CrossDeficitSteps (eligible)
variable {s t : SvmState} {ctx ma session cash q : Ptr}

structure Decision (s : SvmState) (ctx ma session cash : Ptr) (b : Bundle) (xs : List Item) : Prop where
  credit : cash = word b.ma.raw 83
  locked : s.readU64 (ma+91) = word b.ma.raw 91
  order : s.readU64 (ctx+16) = 0 ↔ (xs.map mid).Pairwise (· < ·)
  holds : (s.readU32 (dataPtr session+99)).toNat = prior b
  net : Balance s (ctx+160) b xs
  valid : ∀ x ∈ xs, sound x.leg = true
  width : xs.length ≤ 16

abbrev allowed (b : Bundle) (xs : List Item) :=
  (word b.ma.raw 83).toNat ≤ 10^15 ∧ word b.ma.raw 91 ≤ word b.ma.raw 83 ∧
  (xs.map mid).Pairwise (· < ·)

theorem accepted (h : Decision s ctx ma session cash b xs) :
    eligible ctx ma session cash s = .ok q t ↔
      admissible b xs ∧ q = (s.readU32 (dataPtr session+99)).toUInt64 ∧ t = s := by
  have check : (cash <= 1000000000000000 && s.readU64 (ma+91) <= cash &&
      s.readU64 (ctx+16) == 0) = true ↔ allowed b xs := by
    simp only [Bool.and_eq_true,decide_eq_true_eq,beq_iff_eq,h.order,h.credit,h.locked,allowed,and_assoc]
    rw [UInt64.le_iff_toNat_le];rfl
  rw [eligible,bind (RouteRule.wordLoad ..),bind (RouteRule.wordLoad ..),bind_ok_iff,
    OwnerContext.one]
  simp only [require_ok_iff,check]
  have cond (P : SvmState → Prop) :
      (∃ s1, (allowed b xs ∧ s1 = s) ∧ P s1) ↔ allowed b xs ∧ P s :=
    ⟨by rintro ⟨_,⟨a,rfl⟩,v⟩;exact ⟨a,v⟩,fun v => ⟨s,⟨v.1,rfl⟩,v.2⟩⟩
  rw [cond]
  by_cases ok : allowed b xs
  · have sign := CrossDeficitBalance.deficit h.net h.valid h.width ok.1
    have cnt : (s.readU32 (dataPtr session+99)).toUInt64 ≤ 16 ↔ prior b ≤ 16 := by
      rw [UInt64.le_iff_toNat_le,UInt32.toNat_toUInt64,h.holds];rfl
    rw [and_iff_right ok,bind sign]
    simp [admissible,ok.1,ok.2.1,ok.2.2,loadU32,rawLoadU32,bind_ok_iff,
      require_ok_iff,pure_ok_iff,cnt,and_assoc,-bind_pure_comp]
  · have bad : ¬admissible b xs := fun h => ok ⟨h.1,h.2.1,h.2.2.1⟩
    exact iff_of_false (fun h => ok h.1) (fun h => bad h.1)

end Program.CrossDeficitEligible
