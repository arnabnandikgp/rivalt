import PlacementMark

namespace Program.PlacementClaim
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open WideMemory (Fits Apart value Stored)
open WideDivide (pack)
open Portfolio (Row quantum)
open CollectSequence (bind)
open CollectPending (packed)
variable {s : SvmState} {p slot a n price : Ptr} {x : Row} {short : Bool}

structure Below (p slot a : Ptr) : Prop where
  slotStart : p.toNat+16 ≤ slot.toNat
  slotEnd : slot.toNat+76 ≤ 2^64
  snapshot : p.toNat+16 ≤ a.toNat
  snapshotEnd : a.toNat+243 ≤ 2^64

structure Fields (s : SvmState) (slot a : Ptr) (x : Row) : Prop where
  leg : CollectLeg.leg s slot = x.leg
  index : FundSigned.signed (value s (a+181)) = x.index

theorem run (h : Below p slot a) (f : Fields s slot a x)
    (m : (price.toNat : Int)*quantum = x.price)
    (size : n.toNat = x.leg.q.natAbs) (sign : short = true ↔ x.leg.q < 0) :
    WideOperation.Writes s (PlacementTotals.claim p slot a n price short) p
      (pack (Rivalt.Risk.claim x.leg x.price x.index)) := by
  obtain ⟨_,_,_,_⟩ := h
  have fit : Fits p := by unfold Fits;omega
  have same {t : SvmState} {v : Nat} (out : Stored s t p v) (j : Nat) (cap : j ≤ 60) :
      value t (slot+UInt64.ofNat j) = value s (slot+UInt64.ofNat j) := by
    have off : (slot+UInt64.ofNat j).toNat = slot.toNat+j := u64_add_ofNat_toNat_noWrap (k := j) (by omega)
    exact out.other (by unfold Fits;omega) (.inl (by omega))
  have off : (a+181).toNat = a.toNat + 181 := u64_add_ofNat_toNat_noWrap (k := 181) (by omega)
  obtain ⟨u,one,first⟩ := PlacementMark.mark fit (by unfold Fits;omega : Fits (a+181))
    (.inl (by omega)) f.index m size sign
  obtain ⟨v,two,second⟩ := WideOperation.sub u fit p (slot+12)
  have base : value s (slot+12) = pack x.leg.basis :=
    packed _ _ (by rw [← f.leg];rfl)
  have trade : value s (slot+44) = pack x.leg.trading :=
    packed _ _ (by rw [← f.leg];rfl)
  have fund : value s (slot+60) = pack x.leg.funding :=
    packed _ _ (by rw [← f.leg];rfl)
  have check : value s (slot+28) = pack x.leg.checkpoint :=
    packed _ _ (by rw [← f.leg];rfl)
  erw [first.eq,same first 12 (by decide),base,CollectAmounts.difference] at second
  have partialSum := first.append second
  obtain ⟨w,three,third⟩ := WideOperation.add v fit p (slot+44)
  erw [second.eq,same partialSum 44 (by decide),trade,FundSigned.sum] at third
  have traded := partialSum.append third
  obtain ⟨y,four,fourth⟩ := WideOperation.add w fit p (slot+60)
  erw [third.eq,same traded 60 (by decide),fund,FundSigned.sum] at fourth
  have funded := traded.append fourth
  obtain ⟨t,five,last⟩ := WideOperation.add y fit p (slot+28)
  erw [fourth.eq,same funded 28 (by decide),check,FundSigned.sum] at last
  have amount : x.leg.q * (x.price-x.index) - x.leg.basis + x.leg.trading +
      x.leg.funding + x.leg.checkpoint = Rivalt.Risk.claim x.leg x.price x.index := by
    rw [Int.mul_sub,Rivalt.Risk.claim];omega
  rw [amount] at last
  rw [WideOperation.Writes,PlacementTotals.claim,bind one,bind two,bind three,bind four]
  exact ⟨t,five,funded.append last⟩

end Program.PlacementClaim
