import PlacementBankStep

namespace Program.PlacementIndividualPriceLayout
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlacementBankInput (slots rows)
open AccountView (keyPtr dataPtr)
variable {s : SvmState} {p len height : Ptr} {xs : List SerializedAccSpec} {e : Governance.Env}

/-- The order writer needs the margin key before the margin data,
the complete execution record before the destination, and the signed
message after the destination. Only the fixed accounts are used here. -/
structure Layout (p m r k q : Ptr) : Prop where
  low : 0x400000000 ≤ k.toNat
  owner : k.toNat+32 ≤ m.toNat
  after : r.toNat+124 ≤ q.toNat
  tail : q.toNat+390 ≤ p.toNat

theorem layout (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : PlacementBankStep.Ready s p xs len height e false) :
    let x := slots p xs len
    Layout (OwnerPair.message p xs) (dataPtr x.ma) (dataPtr x.exec)
      (keyPtr x.ma) (dataPtr x.order) := by
  intro x
  have fixed := PlacementRawEntry.input h ready.1
  have many := fixed.many
  have span (i : Nat) (lt : i < 10) :=
    BankSpan.bounds fixed.wire (BankTable.member (Nat.lt_of_lt_of_le lt many)) (fixed.original i lt)
  have ma := span 7 (by decide)
  have recd := span 8 (by decide)
  have dst := span 9 (by decide)
  have atEnd := (BankSlot.setup fixed.wire fixed.low
    (BankTable.member (i:=9) (by omega)) (fixed.original 9 (by decide))).2
  have order : (BankTable.descriptor xs 9).dataLen.toNat = 390 :=
    (BankTable.size (s:=s) (p:=p) (xs:=xs) (i:=9)).symm.trans ready.2.2.2.2.2
  rw [order] at atEnd
  have last := (BankSpan.disjoint recd dst).2
  rw [fixed.exec.width] at last
  refine ⟨?_,(BankSpan.before ma).1,last,atEnd⟩
  have base : 0x400000000 ≤ (accPtr p xs 7).toNat := ma.base
  change 0x400000000 ≤ (keyPtr (accPtr p xs 7)).toNat
  rw [ma.key];omega

end Program.PlacementIndividualPriceLayout
