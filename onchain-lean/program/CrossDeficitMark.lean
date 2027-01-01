import CrossDeficitTotals

namespace Program.CrossDeficitMark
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

structure Terms (s : SvmState) (p a r n price : Ptr) (short : Bool) (x : Item) : Prop where
  low : p.toNat+32 ≤ a.toNat
  endSlot : a.toNat+76 ≤ 2^64
  high : p.toNat+32 ≤ r.toNat
  endRisk : r.toNat+243 ≤ 2^64
  values : PlacementClaim.Fields s a r x.leg
  mark : (price.toNat:Int)*Portfolio.quantum = x.leg.price
  size : n.toNat = x.leg.leg.q.natAbs
  sign : short = true ↔ x.leg.leg.q < 0
  sound : PlacementPreview.sound x.leg = true

def gross (x : Item) := x.leg.leg.q*x.leg.price - x.leg.leg.basis

theorem bounds (ok : PlacementPreview.sound x.leg = true) :
    (gross x).natAbs ≤ 2*10^32 ∧ (trading x).natAbs ≤ 3*10^32 ∧
    (Portfolio.pending x.leg).natAbs ≤ 3*10^32 ∧
    (trading x + Portfolio.pending x.leg).natAbs < 2^127 := by
  obtain ⟨leg,rates⟩ := PlacementPreview.soundIff.mp ok
  have q := ((CollectLeg.valid _).mp leg).1
  simp only [Portfolio.validLeg,List.all_cons,List.all_nil,Portfolio.within,
    Portfolio.coefficientLimit,Bool.and_eq_true,decide_eq_true_eq] at leg
  simp only [CollectRow.Rates,Portfolio.within,Portfolio.priceLimit,Portfolio.quantum,
    Bool.and_eq_true,decide_eq_true_eq] at rates
  have m := Nat.mul_le_mul q (by omega : x.leg.price.natAbs ≤ 10^21)
  have i := Nat.mul_le_mul q (by omega : x.leg.index.natAbs ≤ 10^21)
  rw [← Int.natAbs_mul] at m i
  unfold gross trading Portfolio.pending
  omega

theorem fit (h : Terms s p a r n price short x) : Fits p := by
  have := h.low
  have := h.endSlot
  unfold Fits
  omega

theorem same (h : Terms s p a r n price short x) {v : Nat} (out : Stored s t p v)
    (j : Nat) (lt : j ≤ 60) : value t (a+UInt64.ofNat j) = value s (a+UInt64.ofNat j) := by
  have := h.low
  have := h.endSlot
  have addr : (a+UInt64.ofNat j).toNat = a.toNat+j := u64_add_ofNat_toNat_noWrap (by omega)
  exact out.other (by unfold Fits;omega) (.inl (by omega))

def scaled (p n price : Ptr) (short : Bool) : SolanaM Unit := do
  Wide.product p n price
  Wide.times p p 1000000
  if short then Wide.negate p p

theorem product (h : Terms s p a r n price short x) :
    Writes s (scaled p n price short) p (pack (x.leg.leg.q*x.leg.price)) := by
  obtain ⟨u,op,raw⟩ := WideOperation.product s (fit h) n price
  obtain ⟨t,later,step⟩ := WideOperation.times u (fit h) p 1000000
  have mark : price.toNat * (1000000:Ptr).toNat = pack x.leg.price := by
    rw [← h.mark]
    exact PlacementMark.toPrice price.toNat price.toNat_lt
  rw [raw.eq,Nat.mul_comm n.toNat,Nat.mul_right_comm,mark,FundSigned.product] at step
  rw [WideOperation.Writes,scaled,bind op,bind later,← CollectAmounts.flip _ _ _ _ h.size h.sign]
  cases short
  · exact ⟨t,rfl,raw.append step⟩
  · obtain ⟨v,last,out⟩ := WideOperation.negate t (fit h) p
    rw [step.eq,CollectAmounts.opposite] at out
    exact ⟨v,last,(raw.append step).append out⟩

def marked (p a n price : Ptr) (short : Bool) : SolanaM Unit := do
  scaled p n price short
  Wide.sub p p (a+12)

theorem openClaim (h : Terms s p a r n price short x) :
    Writes s (marked p a n price short) p (pack (gross x)) := by
  obtain ⟨u,op,raw⟩ := product h
  obtain ⟨v,sub,out⟩ := WideOperation.sub u (fit h) p (a+12)
  have base : value s (a+12) = pack x.leg.leg.basis :=
    packed _ _ (by rw [←h.values.leg];rfl)
  erw [raw.eq,same h raw 12 (by decide),base,CollectAmounts.difference] at out
  rw [WideOperation.Writes,marked,bind op]
  exact ⟨v,sub,raw.append out⟩

end Program.CrossDeficitMark
