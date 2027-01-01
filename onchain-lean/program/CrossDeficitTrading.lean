import CrossDeficitMark

namespace Program.CrossDeficitTrading
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open Governance (field asBytes)
open AccountView (keyPtr dataPtr)
open StartRule (Runtime)
open OrderRule (Row)
open AdlPermitRule (pda linked current address)
open MarketReservesRule (typed)
open CrossDeficitRule
variable {rt : Runtime} {slot : UInt64} {b : Bundle} {ix : Bytes} {rest : List Row}
    {xs ys : List Item} {x : Item}
open WideMemory (Fits Apart value Stored)
open WideDivide (pack)
open WideOperation (Writes)
open CollectSequence (bind)
open CollectPending (packed)
variable {s t u : SvmState} {p a r n price : Ptr} {short : Bool}
open CrossDeficitMark (Terms scaled fit same gross)
open AdlPermitNet (Frame saved)

def prepare (p a n price : Ptr) (short : Bool) : SolanaM Unit := do
  CrossDeficitMark.marked p a n price short
  if ← Wide.sign p then Wide.add p p (a+44) else Wide.copy p (a+44)

theorem effect (h : Terms s p a r n price short x) :
    Writes s (prepare p a n price short) p (pack (trading x)) := by
  obtain ⟨t,op,out⟩ := CrossDeficitMark.openClaim h
  have valid : (gross x).natAbs < 2^127 := by
    have := (CrossDeficitMark.bounds h.sound).1
    omega
  have neg : 2^127 ≤ value t p ↔ gross x < 0 := by
    rw [CollectBounds.negative,out.eq,FundSigned.representable _ valid]
  have initial : value s (a+44) = pack x.leg.leg.trading :=
    packed _ _ (by rw [←h.values.leg];rfl)
  have base : value t (a+44) = pack x.leg.leg.trading :=
    (same h out 44 (by decide)).trans initial
  have trade : trading x = x.leg.leg.trading + min (gross x) 0 := rfl
  rw [WideOperation.Writes,prepare,bind op,bind (WideOperation.sign ..),trade]
  simp only [decide_eq_true_eq,neg]
  by_cases loss : gross x < 0
  · obtain ⟨u,call,last⟩ := WideOperation.add t (fit h) p (a+44)
    rw [out.eq,base,FundSigned.sum,Int.add_comm] at last
    rw [ite_eq_left loss,show min (gross x) 0 = gross x by omega]
    exact ⟨u,call,out.append last⟩
  · obtain ⟨u,call,last⟩ := WideOperation.copy t (fit h) (a+44)
    rw [base] at last
    rw [ite_eq_right loss,show min (gross x) 0 = 0 by omega,Int.add_zero]
    exact ⟨u,call,out.append last⟩

def factor (d r n : Ptr) (short : Bool) : SolanaM Unit := do
  Wide.times d (r+181) n
  if !short then Wide.negate d d

theorem factorValue (h : Terms s p a r n price short x) {v : Nat} (initial : Stored s t p v) :
    Writes t (factor (p+16) r n short) (p+16) (pack (-(x.leg.leg.q*x.leg.index))) := by
  have := h.high
  have := h.endRisk
  have pos : (p+16).toNat = p.toNat+16 := u64_add_ofNat_toNat_noWrap (k:=16) (by omega)
  have addr : (r+181).toNat = r.toNat+181 := u64_add_ofNat_toNat_noWrap (k:=181) (by omega)
  have dst : Fits (p+16) := by unfold Fits;omega
  obtain ⟨u,op,out⟩ := WideOperation.times t dst (r+181) n
  have idx : value t (r+181) = pack x.leg.index :=
    (initial.other (by unfold Fits;omega) (.inl (by omega))).trans (packed _ _ h.values.index)
  rw [idx,FundSigned.product] at out
  rw [WideOperation.Writes,factor,bind op,← CollectAmounts.flip _ _ _ _ h.size h.sign]
  cases short
  · obtain ⟨w,call,last⟩ := WideOperation.negate u dst (p+16)
    rw [out.eq,CollectAmounts.opposite] at last
    exact ⟨w,call,out.append last⟩
  · simp only [ite_true,Int.neg_neg]
    exact ⟨u,rfl,out⟩

end Program.CrossDeficitTrading
