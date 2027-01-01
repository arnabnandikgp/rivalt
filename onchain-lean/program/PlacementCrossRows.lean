import PlacementCrossTerms

namespace Program.PlacementCrossRows
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectRows (Book)
open PlacementCrossPrepare (Input)
open PlacementCrossResult (Allowed Output)
open PlacementCrossPrefix (rows)
open PlacementCrossSelected (raw)
open PlacementCrossTerms (pre post partition siblings absent)
open PlacementWireImage (row)
open PlacementMarketInit (blank)
open PlaceIndex (count start)
open Portfolio (Row)

variable {b : Book} {s v : SvmState} {target margin record listing : Ptr}
    {i : Nat} {mid : UInt32} {risk : Raw}

theorem newLeg (mid : UInt32) (risk : Raw) :
    Portfolio.validLeg (row (blank mid) risk).leg = true := by
  have len : (Wire.put (List.replicate 96 0) 0 (encode 4 mid.toNat)).length = 96 := by
    rw [(Wire.overwrite _ _ _ (by rw [Wire.width,List.length_replicate];decide)).1,
      List.length_replicate]
  have zero (j n : Nat) (lo : 4 ≤ j) (hi : j+n ≤ 76) :
      RiskWire.signed (blank mid) j n = RiskWire.signed (List.replicate 96 0) j n := by
    rw [RiskWire.signed,blank,Wire.disjoint64 _ _ _ (by rw [len];decide) _ _ (.inl hi),
      Wire.disjointPut _ _ _ _ _ (by rw [Wire.width,List.length_replicate];decide)
        (.inr (by rw [Wire.width];omega))]
    rfl
  have eq : (row (blank mid) risk).leg = ⟨0,0,0,0,0⟩ := by
    simp only [row,zero 4 8 (by decide) (by decide),zero 12 16 (by decide) (by decide),
      zero 28 16 (by decide) (by decide),zero 44 16 (by decide) (by decide),
      zero 60 16 (by decide) (by decide)]
    rfl
  rw [eq]
  decide

theorem originalLeg (m risk : Raw) (i : Nat) :
    (row ((m.data.drop (start i)).take 96) risk).leg = RiskWire.readLeg m i := by
  have slice (j n : Nat) (fit : j+n ≤ 96) :
      RiskWire.signed ((m.data.drop (start i)).take 96) j n =
      RiskWire.signed m.data (start i+j) n := by
    simp only [RiskWire.signed,Wire.read,List.drop_take,List.take_take,
      Nat.min_eq_left (by omega : n ≤ 96-j),List.drop_drop]
    rfl
  simp only [row,slice 4 8 (by decide),slice 12 16 (by decide),
    slice 28 16 (by decide),slice 44 16 (by decide),slice 60 16 (by decide)]
  rfl

theorem sound (h : Input b s margin record listing target mid) (ok : Allowed b target)
    (valid : ActivateBounds.Valid risk) :
    PlacementPreview.sound (row (raw b target mid) risk) = true := by
  apply PlacementPreview.soundIff.mpr
  refine ⟨?_,PlacementWireImage.rates valid _⟩
  rw [raw]
  split
  · exact newLeg _ _
  · rename_i ne
    rw [originalLeg]
    rcases h.selected with miss | hit
    · exact (ne (UInt64.toNat_inj.mp miss.1)).elim
    · exact (ok.1 _ hit.1).2.1

theorem insert {xs : List Row} {x : Row} (ordered : xs.Pairwise (fun a b => a.market < b.market))
    (key : x.market = mid) :
    (pre mid xs ++ x :: post mid xs).Pairwise (fun a b => a.market < b.market) := by
  rw [List.pairwise_append,List.pairwise_cons]
  refine ⟨ordered.filter _,⟨?_,ordered.filter _⟩,?_⟩
  · intro y mem
    rw [key];exact of_decide_eq_true (List.mem_filter.mp mem).2
  · intro a left y right
    have lt : a.market < mid := of_decide_eq_true (List.mem_filter.mp left).2
    rcases List.mem_cons.mp right with rfl | mem
    · rw [key];exact lt
    · exact UInt32.lt_trans lt (of_decide_eq_true (List.mem_filter.mp mem).2)

theorem checked (h : Input b s margin record listing target mid) (ok : Allowed b target)
    (out : Output b s v target mid i) (valid : ActivateBounds.Valid risk) :
    let xs := rows b target (count b.m)
    PlacementGateTerms.Rows (pre mid xs ++ row (raw b target mid) risk :: post mid xs) := by
  intro xs
  have data := siblings h ok (Nat.le_refl _)
  have eq : pre mid xs ++ post mid xs = xs := partition data.order (absent h ok)
  have len : xs.length < 16 := by
    have countBound := h.init.cap
    have size : xs.length + (if target.toNat < count b.m then 1 else 0) ≤ count b.m := data.length
    split at size
    · omega
    · rename_i large
      have small : count b.m < 16 := by
        rcases ok.2 with ne | lt
        · rcases h.selected with miss | hit
          · exact (ne (UInt64.toNat_inj.mp miss.1)).elim
          · exact (large hit.1).elim
        · exact lt
      omega
  constructor
  · have l := congrArg List.length eq
    rw [List.length_append] at l
    rw [List.length_append,List.length_cons];omega
  · exact (Portfolio.sorted_iff _).mpr (insert data.order
      (by rw [row,PlacementCrossSelected.key h,UInt32.ofNat_toNat]))
  · obtain ⟨_,_,done,_⟩ := out.history
    apply List.all_eq_true.mpr
    intro x mem
    rw [List.mem_append,List.mem_cons] at mem
    rcases mem with prev | rfl | later
    · exact done.valid _ (List.mem_filter.mp prev).1
    · exact sound h ok valid
    · exact done.valid _ (List.mem_filter.mp later).1

end Program.PlacementCrossRows
