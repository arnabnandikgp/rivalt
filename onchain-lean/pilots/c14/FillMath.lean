import Pilot.Fill
import Pilot.Proofs

set_option autoImplicit false
set_option maxRecDepth 8192
set_option maxHeartbeats 2700000
namespace Pilot.FillPolicy
open LeanSVM Pilot.Fill

/-- Three capacity-one books yield three possible pairs. -/
def Pair (x y z : UInt64) : Prop :=
  (x = 1 ∧ y = 1 ∧ z = 0) ∨ (x = 1 ∧ y = 0 ∧ z = 1) ∨ (x = 0 ∧ y = 1 ∧ z = 1)

def Price (a : UInt64) : Prop := (97 ≤ a.toNat ∧ a.toNat ≤ 104) ∨ a.toNat = 10000

theorem best (a b c : UInt64) :
    Pair (takeA a b c) (takeB a b c) (2 - takeA a b c - takeB a b c) ∧
    ((takeA a b c = 1 ∧ takeB a b c = 1 ∧ a ≤ c ∧ b ≤ c) ∨
     (takeA a b c = 1 ∧ takeB a b c = 0 ∧ a ≤ b ∧ c < b) ∨
     (takeA a b c = 0 ∧ takeB a b c = 1 ∧ b < a ∧ c < a)) := by
  simp only [takeA, takeB, Bool.and_eq_true, decide_eq_true_eq, Pair,
    UInt64.le_iff_toNat_le, UInt64.lt_iff_toNat_lt]
  split <;> split <;> simp <;> omega

theorem explicitPair {x y z : UInt64} (valid : (x <= 1 && y <= 1 && z <= 1 && x + y + z == 2) = true) :
    Pair x y z ∧ 2 - x - y = z := by
  simp only [Bool.and_eq_true, decide_eq_true_eq, beq_iff_eq, UInt64.le_iff_toNat_le] at valid
  have split01 (q : UInt64) (h : q.toNat ≤ 1) : q = 0 ∨ q = 1 := by
    have : q.toNat = 0 ∨ q.toNat = 1 := by omega
    exact this.imp (fun h => UInt64.toNat_inj.mp h) (fun h => UInt64.toNat_inj.mp h)
  rcases split01 x valid.1.1.1 with rfl | rfl <;> rcases split01 y valid.1.1.2 with rfl | rfl <;>
    rcases split01 z valid.1.2 with rfl | rfl <;> revert valid <;> unfold Pair <;> decide

theorem bounds {a b : UInt64} (ha : Price a) (hb : Price b) (room : a + b ≤ 208) :
    97 ≤ a.toNat ∧ a.toNat ≤ 104 ∧ 97 ≤ b.toNat ∧ b.toNat ≤ 104 ∧
    (a + b).toNat = a.toNat + b.toNat := by
  unfold Price at *
  have ub : (208 : UInt64).toNat = 208 := rfl
  rw [UInt64.le_iff_toNat_le, UInt64.toNat_add, Nat.mod_eq_of_lt (by omega)] at room
  rw [UInt64.toNat_add, Nat.mod_eq_of_lt (by omega)]
  omega

theorem selected {a b c x y z : UInt64} (ha : Price a) (hb : Price b) (hc : Price c)
    (pair : Pair x y z) (room : cost a b c x y ≤ 208) :
    let g := (cost a b c x y).toNat
    194 ≤ g ∧ g = x.toNat * a.toNat + y.toNat * b.toNat + z.toNat * c.toNat ∧
    (x = 1 → a.toNat ≤ 104) ∧ (y = 1 → b.toNat ≤ 104) ∧ (z = 1 → c.toNat ≤ 104) := by
  rcases pair with ⟨rfl,rfl,rfl⟩ | ⟨rfl,rfl,rfl⟩ | ⟨rfl,rfl,rfl⟩ <;> simp [cost] at *
  · have := bounds ha hb room; omega
  · have := bounds ha hc room; omega
  · have := bounds hb hc room; omega

theorem minimum {a b c x y : UInt64} (hx : x = takeA a b c) (hy : y = takeB a b c)
    (g : Nat) (hg : g = x.toNat * a.toNat + y.toNat * b.toNat + (2 - x - y).toNat * c.toNat) :
    g ≤ a.toNat + b.toNat ∧ g ≤ a.toNat + c.toNat ∧ g ≤ b.toNat + c.toNat := by
  rcases (best a b c).2 with ⟨p,q,u,v⟩ | ⟨p,q,u,v⟩ | ⟨p,q,u,v⟩ <;>
    simp [hx, hy, p, q] at hg <;> simp only [UInt64.le_iff_toNat_le, UInt64.lt_iff_toNat_lt] at u v <;> omega

end Pilot.FillPolicy
