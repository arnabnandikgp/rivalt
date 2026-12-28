import CollectPortfolio

namespace Program.CollectMark
open LeanSVM LeanSVM.Verify Rivalt Venue Portfolio WideMemory GovernInput FundScratch
open WideDivide (pack)
open CollectContribution CollectPortfolio

/-! Interpret the signed marked amount after netting. A row
contributes its negative part only, regardless of the other rows. -/
structure Above (p a : Ptr) : Prop where
  fit : Fits a
  apart : p.toNat+16 ≤ a.toNat

structure Sources (s : SvmState) (p slot r : Ptr) (x : Row) : Prop where
  basis : value s (slot+12) = pack x.leg.basis
  trading : value s (r+16) = pack (settled x).trading
  funding : value s (r+32) = pack (settled x).funding
  base : Above p (slot+12)
  tr : Above p (r+16)
  fu : Above p (r+32)

def adjust (p slot r : Ptr) : SolanaM Unit := do
  Wide.sub p p (slot+12)
  Wide.add p p (r+16)
  Wide.add p p (r+32)

def scaled (p : Ptr) (neg : Prop) [Decidable neg] : SolanaM Unit := do
  Wide.times p p 1000000
  if neg then Wide.negate p p

def mark (p slot r : Ptr) (neg : Prop) [Decidable neg] : SolanaM Unit := do
  scaled p neg
  adjust p slot r

variable {s : SvmState} {p slot r : Ptr} {x : Row} {neg : Prop} [Decidable neg]

theorem signed (fit : Fits p) (hx : Portfolio.valid x = true)
    (start : value s p = gross x) (sign : neg ↔ x.leg.q < 0) :
    WideOperation.Writes s (scaled p neg) p (pack (x.leg.q*x.price)) := by
  have size := (products hx).1
  have asPack : value s p = pack (gross x : Int) := by rw [start];unfold pack;omega
  obtain ⟨u,op,mul⟩ := WideOperation.times s fit p 1000000
  rw [asPack,FundSigned.product,show ((1000000:Ptr).toNat : Int) = quantum by rfl] at mul
  rw [← marked hx]
  by_cases h : neg
  · obtain ⟨t,last,out⟩ := WideOperation.negate u fit p
    rw [mul.eq,CollectAmounts.opposite] at out
    rw [WideOperation.Writes,scaled,ite_eq_left h,ite_eq_left (sign.mp h)]
    exact ⟨_,(bind_ok_iff ..).mpr ⟨(),_,op,last⟩,mul.append out⟩
  · rw [WideOperation.Writes,scaled,ite_eq_right h,ite_eq_right (mt sign.mpr h)]
    exact ⟨_,(bind_ok_iff ..).mpr ⟨(),_,op,rfl⟩,mul⟩

theorem amount (x : Row) :
    x.leg.q*x.price - x.leg.basis + (settled x).trading + (settled x).funding = claim x := by
  simp only [claim,Risk.claim,settled]
  omega

theorem run (fit : Fits p) (hx : Portfolio.valid x = true)
    (start : value s p = gross x) (sign : neg ↔ x.leg.q < 0) (h : Sources s p slot r x) :
    WideOperation.Writes s (mark p slot r neg) p (pack (claim x)) := by
  obtain ⟨u,one,m⟩ := signed fit hx start sign
  obtain ⟨v,two,d⟩ := WideOperation.sub u fit p (slot+12)
  rw [m.eq,m.other h.base.fit (.inl h.base.apart),h.basis,CollectAmounts.difference] at d
  have md := m.append d
  obtain ⟨w,three,tr⟩ := WideOperation.add v fit p (r+16)
  rw [md.eq,md.other h.tr.fit (.inl h.tr.apart),h.trading,FundSigned.sum] at tr
  have full := md.append tr
  obtain ⟨t,four,fu⟩ := WideOperation.add w fit p (r+32)
  rw [full.eq,full.other h.fu.fit (.inl h.fu.apart),h.funding,FundSigned.sum,amount] at fu
  exact ⟨t,(bind_ok_iff ..).mpr ⟨(),_,one,(bind_ok_iff ..).mpr
    ⟨(),_,two,(bind_ok_iff ..).mpr ⟨(),_,three,four⟩⟩⟩,full.append fu⟩

end Program.CollectMark
