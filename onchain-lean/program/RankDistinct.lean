import RankVector

namespace Program.RankDistinct
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open RankMenu (distinct)
open CollectSequence (bind)
variable {s t : SvmState} {p n a b c : Ptr} {msg : Bytes} {k : Nat}

open RankVector (value triple decrease fields)

theorem diff {x y z : Ptr} : (a != x || b != y || c != z) = true ↔
    value a b c ≠ value x y z := by
  simp only [Bool.or_eq_true,bne_iff_ne,value,ne_eq,Prod.mk.injEq,UInt64.toNat_inj]
  grind

theorem extend (P : Nat → Prop) (k : Nat) :
    (∀ j < k+1, P j) ↔ P k ∧ ∀ j < k, P j := by
  constructor
  · exact fun h => ⟨h k (by omega),fun j lt => h j (by omega)⟩
  · rintro ⟨last,prev⟩ j lt
    by_cases eq : j = k
    · exact eq.symm ▸ last
    exact prev j (by omega)

theorem complete (im : BytesAt s p msg) (len : n.toNat * 24 ≤ msg.length) :
    distinct p n a b c s = .ok () t ↔
    (∀ j < n.toNat, value a b c ≠ triple msg j) ∧ t = s := by
  induction countEq : n.toNat generalizing n with
  | zero =>
    have z : n = 0 := UInt64.toNat_inj.mp countEq
    subst n
    rw [distinct,dite_eq_left rfl]
    simp [pure_ok_iff]
  | succ k ih =>
    have nz : n ≠ 0 := by intro z;subst n;simp at countEq
    have eq := decrease nz
    have pre : (n-1).toNat = k := by omega
    have v := fields (n:=n-1) im (by omega)
    rw [pre] at v
    rw [distinct,dite_eq_right nz,bind (RouteRule.wordLoad ..),bind (RouteRule.wordLoad ..),
      bind (RouteRule.wordLoad ..),bind_ok_iff,OwnerContext.one,extend]
    simp only [require_ok_iff,diff,v]
    constructor
    · rintro ⟨_,⟨fresh,rfl⟩,next⟩
      obtain ⟨ok,same⟩ := (ih (n:=n-1) (by omega) pre).mp next
      exact ⟨⟨fresh,ok⟩,same⟩
    · rintro ⟨⟨fresh,ok⟩,same⟩
      exact ⟨s,⟨fresh,rfl⟩,(ih (n:=n-1) (by omega) pre).mpr ⟨ok,same⟩⟩

end Program.RankDistinct
