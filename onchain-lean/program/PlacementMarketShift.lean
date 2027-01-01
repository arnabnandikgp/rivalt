import PlacementMarketMove

namespace Program.PlacementMarketShift
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlacementInsert (shift)
open PlacementMarketMove (Room slot copied memory earlier)
open CollectSequence (bind)
variable {s t u : SvmState} {ma target : Ptr} {n i : Nat}

def Cut (s : SvmState) (ma target : Ptr) (i n : Nat) :=
  i ≤ n ∧ ∀ j, j < n → ((s.readU32 (slot ma j)).toUInt64 < target ↔ j < i)

structure Moved (s t : SvmState) (ma : Ptr) (i n : Nat) : Prop where
  bytes : ∀ j : Ptr, t.mem j =
    if ma.toNat+154+96*(i+1) ≤ j.toNat ∧ j.toNat < ma.toNat+154+96*(n+1)
    then s.mem (j-96) else s.mem j
  stack : t.stackSp = s.stackSp
  trace : traceOf t = traceOf s

theorem unchanged (s : SvmState) (ma : Ptr) (i : Nat) : Moved s s ma i i :=
  ⟨fun j => by rw [ite_eq_right (by omega)],rfl,rfl⟩

theorem extend (h : Room ma) (hi : n+1 < 16) (le : i ≤ n)
    (step : Moved (copied s ma n) t ma i n) : Moved s t ma i (n+1) := by
  refine ⟨fun j => ?_,step.stack,step.trace⟩
  rw [step.bytes]
  split
  · have off : (j-96).toNat = j.toNat-96 := by
      rw [u64_sub_toNat_noWrap (by change 96 ≤ j.toNat;omega)];rfl
    rw [memory h hi,ite_eq_right (by omega),ite_eq_left (by omega)]
  · rw [memory h hi]
    split <;> split <;> first | rfl | omega

/-- Move only the suffix after the selected ordinal. All reads use
the original market keys. The old leading copy of the suffix remains
in the gap until the insertion step initializes that position. -/
theorem run (h : Room ma) (hi : n < 16) (cut : Cut s ma target i n) :
    ∃ t, shift ma target (UInt64.ofNat n) s = .ok (UInt64.ofNat i) t ∧ Moved s t ma i n := by
  induction n generalizing s with
  | zero =>
    have : i = 0 := Nat.eq_zero_of_le_zero cut.1
    subst i
    refine ⟨s,?_,unchanged s ma 0⟩
    rw [shift,dite_eq_left (by rfl)]
    rfl
  | succ n ih =>
    have ne : UInt64.ofNat (n+1) ≠ 0 := by
      rw [ne_eq,← UInt64.toNat_inj,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega),UInt64.toNat_zero]
      omega
    have sub : UInt64.ofNat (n+1)-1 = UInt64.ofNat n := by
      rw [UInt64.ofNat_add,show UInt64.ofNat 1 = 1 by rfl,UInt64.add_sub_cancel]
    have key : loadU32 (slot ma n) 0 s = .ok (s.readU32 (slot ma n)) s := by
      rw [loadU32,UInt64.add_zero];rfl
    rw [shift,dite_eq_right ne,sub,← show slot ma n = PlacementInsert.ptr ma (UInt64.ofNat n) by rfl,
      ← show slot ma (n+1) = PlacementInsert.ptr ma (UInt64.ofNat (n+1)) by rfl,
      bind (h.address n (by omega) s),bind key]
    have bound := cut.1
    split
    · rename_i yes
      have := (cut.2 n (by omega)).mp yes
      have : i = n+1 := by omega
      subst i
      exact ⟨s,rfl,unchanged s ma _⟩
    · rename_i no
      have le : i ≤ n := Nat.le_of_not_gt (fun e => no ((cut.2 n (by omega)).mpr e))
      have before : Cut (copied s ma n) ma target i n := by
        refine ⟨le,fun j lt => ?_⟩
        rw [earlier h hi s lt]
        exact cut.2 j (by omega)
      obtain ⟨u,op,out⟩ := ih (by omega) before
      rw [bind (h.address (n+1) hi s),bind (OwnerBytes.copyStep s _ _ _ (h.span hi))]
      exact ⟨u,op,extend h hi le out⟩

end Program.PlacementMarketShift
