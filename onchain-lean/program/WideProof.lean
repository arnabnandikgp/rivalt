import Wide
import Venue.Epoch

namespace Program.WideProof
open LeanSVM Venue Wire CashWire Owner

/-! Two-word products and binary quotient steps for funding calculations. -/
theorem low (a : UInt64) : (a &&& 0xffffffff).toNat = a.toNat % 2^32 := by
  rw [UInt64.toNat_and]
  exact Nat.and_two_pow_sub_one_eq_mod _ 32

theorem high (a : UInt64) : (a >>> 32).toNat = a.toNat / 2^32 := by
  rw [UInt64.toNat_shiftRight,Nat.shiftRight_eq_div_pow]
  rfl

theorem splitProduct (a b : Nat) :
    let u := a / 2^32
    let v := a % 2^32
    let x := b / 2^32
    let y := b % 2^32
    a*b = u*x*2^64 + (u*y + v*x)*2^32 + v*y := by
  intro u v x y
  have left : a = u*2^32 + v := by unfold u v; omega
  have right : b = x*2^32 + y := by unfold x y; omega
  conv => lhs; rw [left,right,Nat.add_mul,Nat.mul_add,Nat.mul_add]
  have hh : u*2^32*(x*2^32) = u*x*2^64 := by
    rw [show (2:Nat)^64 = 2^32*2^32 by decide]
    ac_rfl
  rw [hh,Nat.mul_right_comm u _ y,← Nat.mul_assoc v x]
  omega

theorem product (a b : UInt64) :
    (Wide.highProduct a b).toNat * 2^64 + (a*b).toNat = a.toNat*b.toNat := by
  have aa := a.toNat_lt
  have bb := b.toNat_lt
  have cap : a.toNat*b.toNat < 2^128 :=
    Nat.lt_of_le_of_lt (Nat.mul_le_mul (Nat.le_pred_of_lt aa) (Nat.le_pred_of_lt bb)) (by decide)
  have parts := splitProduct a.toNat b.toNat
  dsimp only at parts
  have term (u v : Nat) (small : u < 2^32) (other : v < 2^32) :
      u*v ≤ (2^32-1)*(2^32-1) := Nat.mul_le_mul (by omega) (by omega)
  have p0 := term (a.toNat%2^32) (b.toNat%2^32) (by omega) (by omega)
  have p1 := term (a.toNat/2^32) (b.toNat%2^32) (by omega) (by omega)
  have p2 := term (a.toNat%2^32) (b.toNat/2^32) (by omega) (by omega)
  have p3 := term (a.toNat/2^32) (b.toNat/2^32) (by omega) (by omega)
  simp only [Wide.highProduct,UInt64.toNat_add,UInt64.toNat_mul,high,low]
  omega

def digit (extended d : Nat) :=
  if extended < d then 0 else if extended-d < d then 1 else 2

theorem correction (r a d bit : Nat) (small : r < d) (num : a ≤ d) (bitOk : bit ≤ 1) :
    let extended := 2*r + bit*a
    let k := digit extended d
    extended < 3*d ∧ k ≤ 2 ∧ k*d ≤ extended ∧ extended < (k+1)*d := by
  have bound : bit*a ≤ d := Nat.le_trans (Nat.mul_le_mul_right a bitOk) (by simpa using num)
  dsimp only [digit]
  split
  · omega
  · split <;> omega

theorem advance (p q r a d bit : Nat) (relation : q*d+r = p*a)
    (small : r < d) (num : a ≤ d) (bitOk : bit ≤ 1) :
    let extended := 2*r + bit*a
    let k := digit extended d
    let x := (2*p+bit)*a
    2*q+k = x/d ∧ extended-k*d = x%d ∧ x/d ≤ 2*p+bit := by
  intro extended k x
  obtain ⟨_,_,lo,hi⟩ := correction r a d bit small num bitOk
  change k*d ≤ extended at lo
  change extended < (k+1)*d at hi
  have value : x = 2*(q*d)+extended := by
    unfold x extended
    rw [Nat.add_mul,Nat.mul_assoc,← relation,Nat.mul_add]; omega
  have pos : 0 < d := by omega
  have lower : 2*q+k ≤ x/d := by
    rw [Nat.le_div_iff_mul_le pos,Nat.add_mul,Nat.mul_assoc]; omega
  have upper : x/d < 2*q+k+1 := by
    rw [Nat.div_lt_iff_lt_mul pos,Nat.add_assoc,Nat.add_mul,Nat.mul_assoc]; omega
  have eq : 2*q+k = x/d := by omega
  have decomp := Nat.div_add_mod x d
  rw [← eq,Nat.mul_comm d,Nat.add_mul,Nat.mul_assoc] at decomp
  refine ⟨eq,by omega,?_⟩
  apply Nat.le_of_lt_succ
  rw [Nat.div_lt_iff_lt_mul pos,Nat.succ_mul]
  exact Nat.lt_of_le_of_lt (Nat.mul_le_mul_left _ num) (by omega)

theorem stepBounds (p q r a d bit : Nat) (relation : q*d+r = p*a)
    (small : r < d) (num : a ≤ d) (bitOk : bit ≤ 1)
    (input : 2*p+bit < 2^72) (denom : d < 2^126) :
    let extended := 2*r + bit*a
    let k := digit extended d
    extended < 2^128 ∧ 2*q+k < 2^72 ∧ extended-k*d < d ∧
      (2*q+k)*d + (extended-k*d) = (2*p+bit)*a := by
  intro extended k
  obtain ⟨x,y,z⟩ := advance p q r a d bit relation small num bitOk
  obtain ⟨bound,_,lo,hi⟩ := correction r a d bit small num bitOk
  have pos : 0 < d := by omega
  change extended < 3*d at bound
  change 2*q+k = _ at x
  change extended-k*d = _ at y
  rw [x,y]
  exact ⟨by omega,by omega,Nat.mod_lt _ pos,by rw [Nat.mul_comm, Nat.div_add_mod]⟩

/-! Arithmetic model of the nine successive bytes, most significant
bit first. The representation and instruction trace are separate obligations. -/
def scan (a d : Nat) : Nat → Nat → Nat × Nat
  | 0, _ => (0,0)
  | n+1, b =>
    let prev := scan a d n (b/2)
    let extended := 2*prev.2 + (b%2)*a
    let k := digit extended d
    (2*prev.1+k, extended-k*d)

theorem scanExact (a d : Nat) (pos : d > 0) (num : a ≤ d) (n b : Nat) (fit : b < 2^n) :
    scan a d n b = (b*a/d,b*a%d) := by
  induction n generalizing b with
  | zero =>
    have : b = 0 := by simpa using fit
    simp [this,scan]
  | succ n ih =>
    rw [Nat.pow_succ] at fit
    have h := ih (b/2) (by omega)
    let p := b/2
    have ok : (p*a/d)*d + (p*a%d) = p*a := by rw [Nat.mul_comm, Nat.div_add_mod]
    obtain ⟨q,r,_⟩ := advance p (p*a/d) (p*a%d) a d (b%2) ok (Nat.mod_lt _ pos) num (by omega)
    have eq : 2*p+b%2 = b := by unfold p; omega
    rw [eq] at q r
    rw [scan,h]
    exact Prod.ext q r

theorem signed (a b d : Nat) (pos : d > 0) (num : a ≤ d) (fit : b < 2^72)
    (negative : Bool) :
    let qr := scan a d 72 b
    Epoch.divide (if negative then -(↑(b*a) : Int) else ↑(b*a)) d =
      ⟨if negative then -(qr.1 : Int) else qr.1,
       if negative then -(qr.2 : Int) else qr.2,d⟩ := by
  rw [scanExact a d pos num 72 b fit]
  cases negative
  · rfl
  · simp only [Epoch.divide,ite_true,Int.neg_tdiv,Int.neg_tmod]
    rfl

end Program.WideProof
