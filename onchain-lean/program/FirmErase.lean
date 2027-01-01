import FirmStructural

namespace Program.FirmErase
open Venue Wire
open LeanSVM LeanSVM.Verify OwnerImage FundChunk
variable {s t u : SvmState} {p q : Ptr} {i n a b : Nat}

def Zeros (s t : SvmState) (p : Ptr) (n : Nat) :=
  Chunk s t p n (List.replicate n 0)

def loc (p : Ptr) (i : Nat) := p+UInt64.ofNat (12*i)

def Clears (p : Ptr) (n i a : Nat) (op : SolanaM Unit) :=
  ∀ s, ∃ t, op s = .ok () t ∧ (n ≤ i → t = s) ∧
    (i < n → Zeros s t (loc p i) (12*min a (n-i)))

theorem equal (c : Zeros s t p a) (d : Zeros t u q b)
    (pos : q = p+UInt64.ofNat a) (room : p.toNat+a < 2^64) : Zeros s u p (a+b) := by
  have pair := c.join d pos room
  have zero : List.replicate (a+b) (0 : UInt8) =
      List.replicate a 0 ++ List.replicate b 0 := by
    clear pair c d pos room
    induction a with
    | zero => simp
    | succ a ih => rw [Nat.succ_add,List.replicate_succ,List.replicate_succ,ih,List.cons_append]
  rw [← zero] at pair
  exact pair

theorem entry (room : p.toNat+12*n ≤ 2^64) (cap : n ≤ 128) (idx : i < 128) :
    Clears p n i 1 (FirmInstall.erase p (UInt64.ofNat n) (UInt64.ofNat i)) := by
  intro s
  have test : UInt64.ofNat i < UInt64.ofNat n ↔ i < n := by
    rw [UInt64.lt_iff_toNat_lt,UInt64.toNat_ofNat',UInt64.toNat_ofNat',
      Nat.mod_eq_of_lt (by omega),Nat.mod_eq_of_lt (by omega)]
  rw [FirmInstall.erase]
  by_cases h : i < n
  · rw [ite_eq_left (test.mpr h)]
    have same : loc p i = p+12*UInt64.ofNat i := by rw [loc,UInt64.ofNat_mul];rfl
    rw [← same]
    have pos : (loc p i).toNat = p.toNat+12*i := u64_add_ofNat_toNat_noWrap (by omega)
    have at8 : (loc p i+8).toNat = (loc p i).toNat+8 :=
      u64_add_ofNat_toNat_noWrap (k := 8) (by omega)
    have head := word s (loc p i) 0 (by omega)
    have tail := small (s.writeU64 (loc p i) 0) (loc p i+8) 0 (by omega)
    refine ⟨(s.writeU64 (loc p i) 0).writeU32 (loc p i+8) 0,?_,fun _ => by omega,fun _ => ?_⟩
    · simp only [Bind.bind,SolanaM.bind,storeU64,rawStoreU64,UInt64.add_zero,storeU32,rawStoreU32]
    · rw [Nat.min_eq_left (by omega : 1 ≤ n-i)]
      exact head.join tail rfl (by omega)
  · rw [ite_eq_right (mt test.mp h)]
    exact ⟨s,rfl,fun _ => rfl,fun lt => (h lt).elim⟩

end Program.FirmErase
