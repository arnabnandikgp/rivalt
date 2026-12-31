import PlacementMarketInsert

namespace Program.PlacementMarketOrder
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlaceIndex (market count start)
open PlacementMarketMove (Room slot)
open PlacementMarketInsert (Writes)
variable {s : SvmState} {p : Ptr} {ma : Raw} {n wanted : Nat}

/-- The sorted vector has a unique boundary between smaller and larger
market IDs when the selected market is absent. -/
def Between (ma : Raw) (wanted n i : Nat) :=
  i ≤ n ∧ ∀ j, j < n → (j < i → market ma j < wanted) ∧ (i ≤ j → wanted < market ma j)

theorem boundary (sorted : ∀ j k, j < k → k < n → market ma j < market ma k)
    (absent : ∀ j, j < n → market ma j ≠ wanted) :
    ∃ i, Between ma wanted n i := by
  induction n with
  | zero => exact ⟨0,by decide,fun j lt => by omega⟩
  | succ n ih =>
    by_cases small : market ma n < wanted
    · refine ⟨n+1,Nat.le_refl _,fun j lt => ⟨fun _ => ?_,by omega⟩⟩
      by_cases last : j = n
      · exact last ▸ small
      · exact Nat.lt_trans (sorted j n (by omega) (by omega)) small
    · obtain ⟨i,le,prior⟩ := ih (fun j k a b => sorted j k a (by omega))
        (fun j lt => absent j (by omega))
      have := absent n (by omega)
      refine ⟨i,by omega,fun j lt => ?_⟩
      by_cases last : j = n
      · subst j; constructor <;> omega
      · exact prior j (by omega)

theorem unique {i j : Nat} (a : Between ma wanted n i) (b : Between ma wanted n j) : i = j := by
  have := a.1
  have := b.1
  by_cases lt : i < j
  · have := (a.2 i (by omega)).2 (by omega)
    have := (b.2 i (by omega)).1 lt
    omega
  by_cases gt : j < i
  · have := (b.2 j (by omega)).2 (by omega)
    have := (a.2 j (by omega)).1 gt
    omega
  omega

theorem insert (h : Room p) (im : BytesAt s p ma.data) (len : ma.data.length = 1698)
    (width : count ma < 16) (target : UInt32)
    (sorted : ∀ j k, j < k → k < count ma → market ma j < market ma k)
    (absent : ∀ j, j < count ma → market ma j ≠ target.toNat) :
    ∃ i t, Between ma target.toNat (count ma) i ∧
      PlacementInsert.insert p target s = .ok (UInt64.ofNat i) t ∧ Writes s t p i (count ma) target := by
  obtain ⟨i,le,split⟩ := boundary sorted absent
  have cut : PlacementMarketShift.Cut s p target.toUInt64 i (count ma) := by
    refine ⟨le,fun j lt => ?_⟩
    have addr : slot p j = PackedBytes.atOffset p (start j) := by
      rw [slot,PlacementInsert.ptr,PackedBytes.atOffset,start,UInt64.ofNat_add,
        UInt64.ofNat_mul,UInt64.add_assoc];rfl
    have key : (s.readU32 (slot p j)).toNat = market ma j := by
      rw [addr]
      exact read32 im _ (by unfold start;omega)
    rw [UInt64.lt_iff_toNat_lt,UInt32.toNat_toUInt64,UInt32.toNat_toUInt64,key]
    have ⟨a,b⟩ := split j lt
    exact ⟨fun _ => by omega,a⟩
  have size : (s.readU32 (p+150)).toNat = count ma := read32 im 150 (by omega)
  obtain ⟨t,op,writes⟩ := PlacementMarketInsert.run h size width cut
  exact ⟨i,t,⟨le,split⟩,op,writes⟩

theorem capacity (im : BytesAt s p ma.data) (len : ma.data.length = 1698)
    (width : count ma = 16) (target : UInt32) :
    PlacementInsert.insert p target s = .err 6011 s := by
  have size : (s.readU32 (p+150)).toNat = count ma := read32 im 150 (by omega)
  exact PlacementMarketInsert.full (by omega) target

end Program.PlacementMarketOrder
