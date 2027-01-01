import CrossDeficitMark

namespace Program.CrossDeficitDiscount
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

open CrossDeficitPlan (Track status fresh next)
variable {acc : Track}

def update (p a r n price : Ptr) (short : Bool) : SolanaM Unit := do
  if (← loadU8 r 213) != 0 then
    PlacementTotals.claim p a r n price short
    if !(← Wide.sign p) then Wide.add (p+16) (p+16) p

abbrev flag (acc : Track) (x : Item) :=
  if fresh acc x then status x.risk.raw else byte x.risk.raw 213

theorem after (acc : Track) (x : Item) :
    (next acc x).withheld = acc.withheld + if flag acc x = 0 then 0 else max (claim x) 0 := by
  by_cases add : fresh acc x
  · have nz : status x.risk.raw ≠ 0 := by
      rw [status]
      split <;> simp_all
    rw [next,flag,ite_eq_left add,ite_eq_left add,ite_eq_right nz]
  · simp [next,flag,add]

theorem result (h : Terms s p a r n price short x)
    (marked : s.readU8 (r+213) = flag acc x)
    (held : value s (p+16) = pack acc.withheld) :
    ∃ t, update p a r n price short s = .ok () t ∧ Frame s t p ∧
      value t (p+16) = pack (next acc x).withheld := by
  have := h.low
  have := h.endSlot
  have := h.high
  have := h.endRisk
  have pos : (p+16).toNat = p.toNat+16 := u64_add_ofNat_toNat_noWrap (k:=16) (by omega)
  have dst : Fits (p+16) := by unfold Fits;omega
  rw [update,bind (RouteRule.byteLoad ..),after,marked]
  simp only [bne_iff_ne]
  by_cases normal : flag acc x = 0
  · rw [ite_eq_left normal,Int.add_zero,ite_eq_right (show ¬ (flag acc x ≠ 0) from fun no => no normal)]
    exact ⟨s,rfl,⟨fun _ _ => rfl,rfl,rfl⟩,held⟩
  rw [ite_eq_right normal,ite_eq_left normal]
  obtain ⟨u,op,out⟩ := PlacementClaim.run (p:=p)
    ⟨by omega,by omega,by omega,by omega⟩ h.values h.mark h.size h.sign
  have valueAt : value u p = pack (claim x) := out.eq
  have old : value u (p+16) = pack acc.withheld := (out.other dst (.inl (by omega))).trans held
  have fr : Frame s u p := saved out (by omega) (by omega)
  have bound : (claim x).natAbs < 2^127 := by
    have : (claim x).natAbs ≤ 5*10^32 := (PlacementMark.limits h.sound).1
    omega
  have neg : 2^127 ≤ value u p ↔ claim x < 0 := by
    rw [CollectBounds.negative,valueAt,FundSigned.representable _ bound]
  rw [bind op,bind (WideOperation.sign ..)]
  by_cases loss : claim x < 0
  · rw [show max (claim x) 0 = 0 by omega,Int.add_zero,decide_eq_true (neg.mpr loss)]
    exact ⟨u,rfl,fr,old⟩
  · obtain ⟨v,step,last⟩ := WideOperation.add u dst (p+16) p
    rw [old,valueAt,FundSigned.sum] at last
    rw [show max (claim x) 0 = claim x by omega,decide_eq_false (mt neg.mp loss)]
    exact ⟨v,step,fr.thenDo (saved last (by omega) (by omega)),last.eq⟩

end Program.CrossDeficitDiscount
