import CancelKeeperPosition
import CrossDeficitTrading

namespace Program.CrossDeficitPending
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

def calculate (d a r n : Ptr) (short : Bool) : SolanaM Unit := do
  CrossDeficitTrading.factor d r n short
  Wide.add d d (a+28)
  Wide.add d d (a+60)

theorem result (h : Terms s p a r n price short x) (initial : Stored s t p (pack (trading x))) :
    Writes t (calculate (p+16) a r n short) (p+16) (pack (Portfolio.pending x.leg)) := by
  have := h.low
  have := h.endSlot
  have pos : (p+16).toNat = p.toNat+16 := u64_add_ofNat_toNat_noWrap (k:=16) (by omega)
  have dst : Fits (p+16) := by unfold Fits;omega
  have earlier {v : Nat} {w : SvmState} (out : Stored t w (p+16) v)
      (i : Nat) (lt : i ≤ 60) :
      value w (a+UInt64.ofNat i) = value s (a+UInt64.ofNat i) := by
    have addr : (a+UInt64.ofNat i).toNat = a.toNat+i := u64_add_ofNat_toNat_noWrap (by omega)
    exact (out.other (by unfold Fits;omega) (.inl (by omega))).trans (same h initial i lt)
  have cp : value s (a+28) = pack x.leg.leg.checkpoint :=
    packed _ _ (by rw [←h.values.leg];rfl)
  have fund : value s (a+60) = pack x.leg.leg.funding :=
    packed _ _ (by rw [←h.values.leg];rfl)
  obtain ⟨u,first,idx⟩ := CrossDeficitTrading.factorValue h initial
  obtain ⟨v,second,check⟩ := WideOperation.add u dst (p+16) (a+28)
  erw [idx.eq,earlier idx 28 (by decide),cp,FundSigned.sum] at check
  obtain ⟨w,third,net⟩ := WideOperation.add v dst (p+16) (a+60)
  erw [check.eq,earlier (idx.append check) 60 (by decide),fund,FundSigned.sum] at net
  have sum : -(x.leg.leg.q*x.leg.index) + x.leg.leg.checkpoint + x.leg.leg.funding =
      Portfolio.pending x.leg := by unfold Portfolio.pending;omega
  rw [sum] at net
  rw [WideOperation.Writes,calculate,bind first,bind second]
  exact ⟨w,third,(idx.append check).append net⟩

theorem coefficient (s : SvmState) (p : Ptr) :
    CancelKeeperRow.coefficient p s = SolanaM.require
      (Portfolio.within (FundSigned.signed (value s p)) Portfolio.coefficientLimit) 6010 s := by
  have original := CollectCoefficient.check s p
  have cap := CancelKeeperPosition.same
    (Portfolio.within (FundSigned.signed (value s p)) Portfolio.coefficientLimit) s
  rw [←original] at cap
  rw [cap]
  simp only [CancelKeeperRow.coefficient,Collect.coefficient,Bind.bind,SolanaM.bind,
    loadU64,rawLoadU64]
  exact CancelKeeperPosition.same _ _

abbrev valid (x : Item) :=
  Portfolio.within (Portfolio.pending x.leg) Portfolio.coefficientLimit = true ∧
    Portfolio.within (trading x) Portfolio.coefficientLimit = true

def coefficients (p : Ptr) : SolanaM Unit := do
  CancelKeeperRow.coefficient (p+16)
  CancelKeeperRow.coefficient p

theorem checked (h : Terms s p a r n price short x)
    (initial : Stored s t p (pack (trading x)))
    (second : Stored t u (p+16) (pack (Portfolio.pending x.leg))) :
    (value u p = pack (trading x)) ∧
    (∀ w, coefficients p u = .ok () w ↔ valid x ∧ w = u) := by
  have := h.low
  have := h.endSlot
  have pos : (p+16).toNat = p.toNat+16 := u64_add_ofNat_toNat_noWrap (k:=16) (by omega)
  have trade := (second.other (fit h) (.inr (by omega))).trans initial.eq
  obtain ⟨_,bound,limit,_⟩ := CrossDeficitMark.bounds h.sound
  refine ⟨trade,fun w => ?_⟩
  rw [coefficients,bind_ok_iff,OwnerContext.one]
  simp only [coefficient,require_ok_iff,and_assoc,exists_and_left,exists_eq_left,valid,trade,
    second.eq,FundSigned.representable _ (by omega : (trading x).natAbs < 2^127),
    FundSigned.representable _ (by omega : (Portfolio.pending x.leg).natAbs < 2^127)]

end Program.CrossDeficitPending
