import WideStep
import CrossDeficitPending

namespace Program.CrossDeficitPrepare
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

open CrossDeficitPending (coefficients valid calculate checked)
open CrossDeficitHold (prepare)

def net (x : Item) := trading x + Portfolio.pending x.leg

theorem parts (p a r n price : Ptr) (short : Bool) :
    prepare p a r n price short = (do
      CrossDeficitTrading.prepare p a n price short
      calculate (p+16) a r n short
      coefficients p
      Wide.add p p (p+16) : SolanaM Unit) := by
  simp only [prepare,CrossDeficitTrading.prepare,CrossDeficitMark.marked,scaled,calculate,
    CrossDeficitTrading.factor,coefficients,GovernRole.assoc,WideStep.branch,CreateInvoke.pureBind]

theorem refused (bad : ¬ valid x) (h : ∀ w, coefficients p u = .ok () w ↔ valid x ∧ w = u) :
    coefficients p u = .err 6010 u := by
  have denied : coefficients p u ≠ .ok () u := fun eq => bad ((h u).mp eq).1
  have outcome (a : Ptr) : CancelKeeperRow.coefficient a u = .ok () u ∨
      CancelKeeperRow.coefficient a u = .err 6010 u := by
    rw [CrossDeficitPending.coefficient]
    cases Portfolio.within (FundSigned.signed (value u a)) Portfolio.coefficientLimit
    · exact .inr rfl
    · exact .inl rfl
  rw [coefficients] at denied ⊢
  rcases outcome (p+16) with ok|no
  · rw [bind ok] at denied ⊢
    exact (outcome p).resolve_left denied
  · rw [CollectSequence.refused no]

theorem result (h : Terms s p a r n price short x) :
    ∃ t, Frame s t p ∧
      (if valid x then
        prepare p a r n price short s = .ok () t ∧ value t p = pack (net x)
       else prepare p a r n price short s = .err 6010 t) := by
  obtain ⟨t,first,trade⟩ := CrossDeficitTrading.effect h
  obtain ⟨u,second,pending⟩ := CrossDeficitPending.result h trade
  have := h.low
  have := h.endSlot
  have pos : (p+16).toNat = p.toNat+16 := u64_add_ofNat_toNat_noWrap (k:=16) (by omega)
  have fr : Frame s u p :=
    (saved trade (by omega) (by omega)).thenDo (saved pending (by omega) (by omega))
  obtain ⟨old,gate⟩ := checked h trade pending
  by_cases ok : valid x
  · have pass : coefficients p u = .ok () u := (gate u).mpr ⟨ok,rfl⟩
    obtain ⟨v,final,savedLast⟩ := WideOperation.add u (fit h) p (p+16)
    rw [old,pending.eq,FundSigned.sum] at savedLast
    refine ⟨v,fr.thenDo (saved savedLast (by omega) (by omega)),?_⟩
    rw [ite_eq_left ok,parts,bind first,bind second,bind pass]
    exact ⟨final,savedLast.eq⟩
  · refine ⟨u,fr,?_⟩
    rw [ite_eq_right ok,parts,bind first,bind second,CollectSequence.refused (refused ok gate)]

theorem owing (ok : PlacementPreview.sound x.leg = true) (out : value s p = pack (net x)) :
    Wide.sign p s = .ok (decide (0 < debt x)) s := by
  have lim : (net x).natAbs < 2^127 := (CrossDeficitMark.bounds ok).2.2.2
  have eq : 2^127 ≤ value s p ↔ 0 < debt x := by
    rw [CollectBounds.negative,out,FundSigned.representable _ lim]
    unfold net debt
    omega
  rw [WideOperation.sign]
  simp only [eq]

theorem amount (ok : PlacementPreview.sound x.leg = true)
    (out : value s p = pack (net x)) (yes : 0 < debt x)
    (room : Fits p) : Writes s (Wide.negate p p) p (debt x) := by
  have lim : (net x).natAbs < 2^127 := (CrossDeficitMark.bounds ok).2.2.2
  obtain ⟨u,op,step⟩ := WideOperation.negate s room p
  have eq : pack (-(net x)) = debt x := by
    change (-(net x) % 2^128).toNat = (-(net x)).toNat
    change 0 < (-(net x)).toNat at yes
    rw [Int.emod_eq_of_lt (by omega) (by omega)]
  rw [out,CollectAmounts.opposite,eq] at step
  exact ⟨u,op,step⟩

end Program.CrossDeficitPrepare
