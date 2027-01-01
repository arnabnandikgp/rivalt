import FlatDefaultScale

namespace Program.FlatDefaultLimits
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open WideValue (join)
open FlatDefaultRule (cap scale)
open SweepFeesMath (plus minus)
variable {x y z k n p a c r g e : Ptr}

theorem eligible :
    (n <= x && x <= Cash.cap && x <= y && c <= Cash.cap && g <= c && p <= e &&
       n <= c-(if p == e then g else 0)) = true ↔
    n.toNat ≤ x.toNat ∧ x.toNat ≤ cap ∧ x.toNat ≤ y.toNat ∧
    c.toNat ≤ cap ∧ g.toNat ≤ c.toNat ∧ p.toNat ≤ e.toNat ∧
    (if p.toNat = e.toNat then g.toNat else 0) + n.toNat ≤ c.toNat := by
  simp only [Bool.and_eq_true,decide_eq_true_eq,UInt64.le_iff_toNat_le,beq_iff_eq,
    ←UInt64.toNat_inj,show Cash.cap.toNat = cap by rfl,and_assoc]
  by_cases same : p.toNat = e.toNat
  · simp only [same,ite_true]
    by_cases fit : g.toNat ≤ c.toNat
    · rw [minus fit]
      omega
    · omega
  · simp only [ite_eq_right same,UInt64.sub_zero,Nat.zero_add]

theorem room (prior : join x y < scale) : y = 0 ∧ x.toNat < scale := by
  rw [←UInt64.toNat_inj,UInt64.toNat_zero]
  unfold join scale at *
  omega

theorem clean : x.toNat < scale ∧ y = 0 ↔ join x y < scale := by
  constructor
  · rintro ⟨h,rfl⟩
    simpa [join] using h
  · exact fun h => (room h).symm

theorem rounded (avail : join x y ≤ cap*scale) (prior : p.toNat < scale) :
    (FlatDefaultPlan.whole x y + (FlatDefaultPlan.fraction x y + p +
      (FlatDefaultPlan.scale-1)) / FlatDefaultPlan.scale).toNat =
    (join x y + p.toNat + (scale-1))/scale := by
  obtain ⟨d,f⟩ := FlatDefaultScale.divide avail
  rw [UInt64.toNat_add,UInt64.toNat_div,UInt64.toNat_add,UInt64.toNat_add,d,f,
    show FlatDefaultPlan.scale.toNat = scale by rfl,
    show (FlatDefaultPlan.scale-1).toNat = scale-1 by rfl]
  unfold cap scale at *
  omega

theorem reserve (avail : join x y ≤ cap*scale) (prior : p.toNat < scale) (amount : n.toNat ≤ cap) :
    let used := FlatDefaultPlan.whole x y + (FlatDefaultPlan.fraction x y + p +
      (FlatDefaultPlan.scale-1)) / FlatDefaultPlan.scale
    (used <= c && used+n <= Cash.cap && n <= 0xffffffffffffffff-c) = true ↔
    join x y+p.toNat ≤ c.toNat*scale ∧ join x y+p.toNat+n.toNat*scale ≤ cap*scale ∧
    c.toNat+n.toNat < 2^64 := by
  have := c.toNat_lt
  have bound : c.toNat ≤ (0xffffffffffffffff:Ptr).toNat := by change _ ≤ 18446744073709551615;omega
  simp only [Bool.and_eq_true,decide_eq_true_eq,UInt64.le_iff_toNat_le,minus bound,
    UInt64.toNat_add,rounded avail prior,show Cash.cap.toNat = cap by rfl,
    show (0xffffffffffffffff:Ptr).toNat = 18446744073709551615 by rfl]
  unfold cap scale at *
  omega

theorem fits :
    (a <= 0xffffffffffffffff-y && (if x+z < x then 1 else 0) <= 0xffffffffffffffff-y-a) = true ↔
    join z y+join x a < 2^128 := by
  have hx := x.toNat_lt
  have hz := z.toNat_lt
  have hy := y.toNat_lt
  have bound : y.toNat ≤ (0xffffffffffffffff:Ptr).toNat := by change _ ≤ 18446744073709551615;omega
  simp only [Bool.and_eq_true,decide_eq_true_eq,UInt64.le_iff_toNat_le,minus bound,
    UInt64.lt_iff_toNat_lt,UInt64.toNat_add,join,
    show (0xffffffffffffffff:Ptr).toNat = 18446744073709551615 by rfl]
  by_cases ok : a.toNat ≤ (0xffffffffffffffff-y).toNat
  · rw [minus ok,minus bound,show (0xffffffffffffffff:Ptr).toNat = 18446744073709551615 by rfl]
    split <;> simp only [UInt64.toNat_one,UInt64.toNat_zero] <;> omega
  · rw [minus bound,show (0xffffffffffffffff:Ptr).toNat = 18446744073709551615 by rfl] at ok
    omega

theorem sequence (x : Ptr) : (x != 0xffffffffffffffff) = true ↔ x.toNat + 1 < 2^64 := by
  have := x.toNat_lt
  rw [bne_iff_ne,ne_eq,←UInt64.toNat_inj,show (0xffffffffffffffff:Ptr).toNat = 18446744073709551615 by rfl]
  omega

theorem full (x y p r w n : Ptr) (bound : n.toNat ≤ cap) :
    ((FlatDefaultPlan.limited x y && p < FlatDefaultPlan.scale && r == 0) = true ∧
      (let used := FlatDefaultPlan.whole x y + (FlatDefaultPlan.fraction x y + p +
        (FlatDefaultPlan.scale-1)) / FlatDefaultPlan.scale
       (used <= w && used+n <= Cash.cap && n <= 0xffffffffffffffff-w) = true)) ↔
    join p r < scale ∧ join x y + join p r ≤ w.toNat*scale ∧
    join x y + join p r + n.toNat*scale ≤ cap*scale ∧ w.toNat+n.toNat < 2^64 := by
  have early : (FlatDefaultPlan.limited x y && p < FlatDefaultPlan.scale && r == 0) = true ↔
      join x y ≤ cap*scale ∧ join p r < scale := by
    simp only [Bool.and_eq_true,FlatDefaultScale.limited,beq_iff_eq,decide_eq_true_eq,
      UInt64.lt_iff_toNat_lt,show FlatDefaultPlan.scale.toNat = scale by rfl,and_assoc,clean]
  rw [early]
  by_cases fits : join x y ≤ cap*scale ∧ join p r < scale
  · obtain ⟨zero,small⟩ := room fits.2
    have rp : p.toNat = join p r := by simp [zero,join]
    have test := reserve (n:=n) (c:=w) fits.1 small bound
    dsimp only at test
    rw [test,rp]
    simp [fits]
  · have no : ¬ (join p r < scale ∧ join x y + join p r ≤ w.toNat*scale ∧
        join x y + join p r + n.toNat*scale ≤ cap*scale ∧ w.toNat+n.toNat < 2^64) := by
      intro yes
      exact fits ⟨by have := yes.2.2.1;omega,yes.1⟩
    simp [fits,no]

end Program.FlatDefaultLimits
