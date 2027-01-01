import FillVolume
import FillFee

namespace Program.FillLimit
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open FillAmount (fee net gross accepts)
variable {a b c x y z q limit budget : Ptr} {buy : Bool}

open FillFee (charge proceeds permitted)
open FillVolume (fits volumeIff supportIff sum)

def Allowed (buy : Bool) (q limit budget a b c x y z : Nat) :=
  0 < q ∧ q ≤ 200000000 ∧ a+b+c = q ∧
  (a = 0 ∨ b = 0 ∨ c = 0) ∧
  (a = 0 ↔ x = 0) ∧ (b = 0 ↔ y = 0) ∧ (c = 0 ↔ z = 0) ∧
  x+y+z ≤ 1000000000000000 ∧ permitted buy (x+y+z) budget limit

theorem checked :
    accepts buy q limit budget a b c x y z = true ↔
      Allowed buy q.toNat limit.toNat budget.toNat a.toNat b.toNat c.toNat x.toNat y.toNat z.toNat := by
  simp only [accepts,Allowed,Bool.and_eq_true,volumeIff,supportIff,fits,and_assoc]
  have bound : (1000000000000000 : Ptr).toNat = 1000000000000000 := rfl
  rw [bound]
  by_cases ok : x.toNat+y.toNat+z.toNat ≤ 1000000000000000
  · have g := sum (a:=x) (b:=y) (c:=z) (by omega)
    rw [FillFee.priceIff (by rw [g];exact ok),g]
  · simp only [ok,false_and]

structure Quoted (buy : Bool) (q limit budget a b c x y z : Ptr) : Prop where
  size : a.toNat+b.toNat+c.toNat = q.toNat
  present : 0 < q.toNat ∧ 0 < (gross x y z).toNat
  grossExact : (gross x y z).toNat = x.toNat+y.toNat+z.toNat
  feeExact : (fee (gross x y z)).toNat = charge (x.toNat+y.toNat+z.toNat)
  feePositive : 0 < (fee (gross x y z)).toNat
  feeCap : (fee (gross x y z)).toNat ≤ budget.toNat
  netExact : (net buy (gross x y z)).toNat = proceeds buy (x.toNat+y.toNat+z.toNat)
  signedLimit : if buy then (net buy (gross x y z)).toNat ≤ limit.toNat
    else limit.toNat ≤ (net buy (gross x y z)).toNat

theorem quote (ok : accepts buy q limit budget a b c x y z = true) :
    Quoted buy q limit budget a b c x y z := by
  obtain ⟨pos,_,qty,_,one,two,three,bound,feeCap,cap⟩ := checked.mp ok
  have gp : 0 < x.toNat+y.toNat+z.toNat := by omega
  have g := sum (a:=x) (b:=y) (c:=z) (by omega)
  have lo : (gross x y z).toNat ≤ 1000000000000000 := by omega
  have paid := FillFee.exact lo
  have total := FillFee.netValue (buy:=buy) lo
  rw [g] at paid total
  have rounded := FillFee.rounded (x.toNat+y.toNat+z.toNat)
  exact ⟨qty,⟨pos,by omega⟩,g,paid,by omega,by omega,total,by rw [total];exact cap⟩

end Program.FillLimit
