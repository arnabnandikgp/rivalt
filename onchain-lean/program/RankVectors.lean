import RankDistinct

namespace Program.RankVectors
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open RankMenu (legal distinct vectors)
open CollectSequence (bind)
variable {s t : SvmState} {p n makers q a b c : Ptr} {msg : Bytes} {i k : Nat}

open RankVector (Good value triple decrease fields bounded)

def accepted (m q : Nat) (row : Nat × Nat × Nat) :=
  Good m q row.1 row.2.1 row.2.2

def Valid (msg : Bytes) (m q n : Nat) :=
  ∀ i < n, accepted m q (triple msg i) ∧ ∀ j < i, triple msg i ≠ triple msg j

theorem complete (im : BytesAt s p msg) (len : n.toNat * 24 ≤ msg.length) :
    vectors p makers q n s = .ok () t ↔
      Valid msg makers.toNat q.toNat n.toNat ∧ t = s := by
  induction countEq : n.toNat generalizing n with
  | zero =>
    have z : n = 0 := UInt64.toNat_inj.mp countEq
    subst n
    rw [vectors,dite_eq_left rfl]
    simp [Valid,pure_ok_iff]
  | succ k ih =>
    have nz : n ≠ 0 := by intro z;subst n;simp at countEq
    have eq := decrease nz
    have pre : (n-1).toNat = k := by omega
    have v := fields (n:=n-1) im (by omega)
    rw [pre] at v
    have step (a b c : Ptr) (hit : value a b c = triple msg k) :
        (do SolanaM.require (legal makers q a b c) 6025
            distinct p (n-1) a b c
            vectors p makers q (n-1)) s = .ok () t ↔
          Valid msg makers.toNat q.toNat (k+1) ∧ t = s := by
      have allowed : legal makers q a b c = true ↔
          accepted makers.toNat q.toNat (triple msg k) := by
        rw [bounded,← hit]
        rfl
      have before (u : SvmState) := RankDistinct.complete (t:=u) (n:=n-1)
        (a:=a) (b:=b) (c:=c) im (by omega)
      have checked (u : SvmState) :
          distinct p (n-1) a b c s = .ok () u ↔
            (∀ j < k, triple msg k ≠ triple msg j) ∧ u = s := by
        rw [before,pre,hit]
      have allow (u : SvmState) :
          SolanaM.require (legal makers q a b c) 6025 s = .ok () u ↔
            accepted makers.toNat q.toNat (triple msg k) ∧ u = s := by
        rw [require_ok_iff,allowed]
      rw [RestingRows.first allow (RestingRows.first checked (ih (n:=n-1) (by omega) pre))]
      unfold Valid
      rw [RankDistinct.extend]
      simp only [and_assoc]
    rw [vectors,dite_eq_right nz,bind (RouteRule.wordLoad ..),bind (RouteRule.wordLoad ..),
      bind (RouteRule.wordLoad ..)]
    exact step _ _ _ v

end Program.RankVectors
