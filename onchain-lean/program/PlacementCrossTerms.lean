import PlacementCrossSelected

namespace Program.PlacementCrossTerms
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectRows (Book)
open PlacementCrossPrepare (Input)
open PlacementCrossResult (Allowed Output)
open PlacementCrossPrefix (rows)
open PlacementCrossSelected (raw)
open PlacementCrossVisit (ordinal)
open PlacementWireImage (row)
open PlaceIndex (market count start)
open Portfolio (Row)

variable {b : Book} {s v : SvmState} {target margin record listing : Ptr}
    {i j n : Nat} {mid : UInt32} {x : Row} {risk : Raw}

def pre (mid : UInt32) (xs : List Row) := xs.filter (fun x => x.market < mid)
def post (mid : UInt32) (xs : List Row) := xs.filter (fun x => mid < x.market)

theorem partition {xs : List Row} (sorted : xs.Pairwise (fun x y => x.market < y.market))
    (absent : ∀ x ∈ xs, x.market ≠ mid) :
    pre mid xs ++ post mid xs = xs := by
  induction xs with
  | nil => rfl
  | cons x xs ih =>
    obtain ⟨below,order⟩ := List.pairwise_cons.mp sorted
    have ne := absent x (by simp)
    have rest := ih order (fun y mem => absent y (by simp [mem]))
    unfold pre post at *
    by_cases lt : x.market < mid
    · have no := UInt32.not_lt.mpr (UInt32.le_of_lt lt)
      simp [lt,no,rest]
    · have gt : mid < x.market := by
        rw [UInt32.lt_iff_toNat_lt] at lt ⊢
        rw [ne_eq,← UInt32.toNat_inj] at ne
        omega
      have empty : xs.filter (fun y => y.market < mid) = [] := by
        apply List.filter_eq_nil_iff.mpr
        intro y mem
        have := below y mem
        simp only [decide_eq_true_eq]
        exact UInt32.not_lt.mpr (UInt32.le_of_lt (UInt32.lt_trans gt this))
      rw [empty,List.nil_append] at rest
      simp [lt,gt,empty,rest]

theorem marketAt (h : Input b s margin record listing target mid) (cap : j < count b.m)
    (hit : CollectRows.load b j = some x) : x.market.toNat = market b.m j := by
  have small : j < 16 := Nat.lt_of_lt_of_le cap h.init.cap
  rw [CollectRows.market hit,← CollectDirectory.index h.init.site.margin h.init.site.size small]
  exact read32 h.init.site.margin _ (by rw [h.init.site.size];omega)

structure Siblings (b : Book) (target : Ptr) (n : Nat) : Prop where
  order : (rows b target n).Pairwise (fun x y => x.market < y.market)
  source : ∀ x ∈ rows b target n, ∃ j < n, j ≠ target.toNat ∧ x.market.toNat = market b.m j
  length : (rows b target n).length + (if target.toNat < n then 1 else 0) ≤ n

theorem siblings (h : Input b s margin record listing target mid)
    (ok : Allowed b target) (bound : n ≤ count b.m) : Siblings b target n := by
  have sorted := PlacementCrossPrepare.sorted ok.1 h.init.site h.init.cap
  induction n with
  | zero => exact ⟨by simp [rows],by simp [rows],by simp [rows]⟩
  | succ n ih =>
    have prior := ih (by omega)
    have low : n < count b.m := by omega
    have ord : (ordinal n).toNat = n := by
      rw [ordinal,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by have := h.init.cap;omega)]
    have old := prior.length
    by_cases same : target = ordinal n
    · have eq : rows b target (n+1) = rows b target n := by simp [rows,List.range_succ,same]
      have sel : target.toNat = n := by rw [same,ord]
      refine ⟨by rw [eq];exact prior.order,?_,by rw [eq];split at old <;> split <;> omega⟩
      intro x mem
      rw [eq] at mem
      obtain ⟨j,lt,rest⟩ := prior.source x mem
      exact ⟨j,by omega,rest⟩
    · have ne : target.toNat ≠ n := fun z => same (UInt64.toNat_inj.mp (z.trans ord.symm))
      obtain ⟨risk,quote⟩ := (ok.1 n low).2.2 same
      let y := CollectRates.row b.m risk n
      have elem : y.market.toNat = market b.m n := marketAt h low quote.selected
      have eq : rows b target (n+1) = rows b target n ++ [y] := by
        simp [rows,List.range_succ,same,quote.selected,y]
      constructor
      · rw [eq,List.pairwise_append]
        refine ⟨prior.order,by simp,?_⟩
        intro x mem z last
        obtain ⟨j,lt,_,key⟩ := prior.source x mem
        rw [List.mem_singleton.mp last,UInt32.lt_iff_toNat_lt,key,elem]
        exact sorted _ _ lt low
      · intro x mem
        rw [eq,List.mem_append,List.mem_singleton] at mem
        rcases mem with prev | rfl
        · obtain ⟨j,lt,rest⟩ := prior.source x prev
          exact ⟨j,by omega,rest⟩
        · exact ⟨n,by omega,Ne.symm ne,elem⟩
      · rw [eq,List.length_append,List.length_singleton]
        split at old <;> split <;> omega

theorem absent (h : Input b s margin record listing target mid) (ok : Allowed b target) :
    ∀ x ∈ rows b target (count b.m), x.market ≠ mid := by
  intro x mem eq
  obtain ⟨j,lt,ne,id⟩ := (siblings h ok (Nat.le_refl _)).source x mem
  rw [eq] at id
  have sorted := PlacementCrossPrepare.sorted ok.1 h.init.site h.init.cap
  rcases h.selected with miss | hit
  · exact miss.2 j lt id.symm
  · by_cases less : j < target.toNat
    · have := sorted j _ less hit.1
      rw [hit.2.1] at this;omega
    · exact hit.2.2 j (by omega) lt id.symm

end Program.PlacementCrossTerms
