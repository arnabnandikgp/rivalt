import LaneCashFunded

namespace Program.LaneCashValuation
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open WideDivide (pack)
open WideMemory (value Fits Apart Stored)
open Portfolio (Row valid settled due)
open CollectContribution (gross price weight products)
open CollectScratch (Area Fields Offsets)
open FundScratch (Tail)
open LaneCashHealth (Policy)
variable {s t u v y z : SvmState} {ctx ip risk size rate q slot r : Ptr}
  {x : Row} {p : Policy} {neg : Bool}

def weighted (x : Row) (p : Policy) := gross x * p.stressBps

theorem bounds (ok : valid x) (rate : p.stressBps ≤ 10000) :
    weight x < 2^128 ∧ weighted x p < 2^128 := by
  have one := (products ok).2
  have two := Nat.mul_le_mul (products ok).1 rate
  unfold weighted
  omega

theorem scale (ok : valid x) :
    price x * 1000000 = x.price.toNat ∧
    ∀ k, gross x * k * 1000000 = LaneCashHealth.gross x * k := by
  have hx := (CollectContribution.priceScale ok).2.2
  unfold Portfolio.quantum at hx
  have exactPrice : price x * 1000000 = x.price.toNat := by omega
  refine ⟨exactPrice,fun k => ?_⟩
  rw [gross,Nat.mul_assoc _ k,Nat.mul_comm k,← Nat.mul_assoc, Nat.mul_assoc _ (price x),
    exactPrice,LaneCashHealth.gross]

def loss (dst q : Ptr) : SolanaM Unit := do
  if ← Wide.sign q then Wide.negate dst q

theorem check (ok : valid x) (fit : Fits r) (empty : value s r = 0)
    (paid : value s q = pack (CollectContribution.claim x)) :
    WideOperation.Writes s (loss r q) r (LaneCashHealth.unpaid x) := by
  have lim : (CollectContribution.claim x).natAbs < 2^127 := by
    have := (CollectContribution.bounds ok).2.2.1
    omega
  have h := FundSigned.representable _ lim
  rw [← paid] at h
  have test := CollectCredits.neg s q _ h
  simp only [WideOperation.Writes,loss,Bind.bind,SolanaM.bind,test,decide_eq_true_eq]
  change ∃ t, _ ∧ Stored s t r (-(CollectContribution.claim x)).toNat
  split
  · rename_i neg
    obtain ⟨t,last,out⟩ := WideOperation.negate s fit q
    have eq : pack (-(CollectContribution.claim x)) = (-(CollectContribution.claim x)).toNat := by
      unfold pack
      omega
    rw [paid,CollectAmounts.opposite,eq] at out
    exact ⟨t,last,out⟩
  · rename_i pos
    rw [show (-(CollectContribution.claim x)).toNat = 0 by omega]
    exact ⟨s,rfl,empty,fun _ _ => rfl,rfl,rfl⟩

structure Layout (ctx ip risk : Ptr) : Prop where
  lower : ctx.toNat+472 ≤ ip.toNat
  upper : ctx.toNat+472 ≤ risk.toNat
  pos : ip.toNat+157 ≤ 2^64
  table : risk.toNat+243 ≤ 2^64

theorem area (h : Layout ctx ip risk) : Area ctx (ip+53) (ctx+160) risk := by
  obtain ⟨_,_,_,_⟩ := h
  have a : (ip+53).toNat = ip.toNat+53 := u64_add_ofNat_toNat_noWrap (k:=53) (by omega)
  have b : (ctx+160).toNat = ctx.toNat+160 := u64_add_ofNat_toNat_noWrap (k:=160) (by omega)
  exact ⟨by omega,by omega,by omega,by omega,by omega⟩

end Program.LaneCashValuation
