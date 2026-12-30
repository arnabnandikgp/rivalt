import BankMarginStart

namespace Program.BankMarginRead
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankTable BankAuthority BankSetupSpace CreateBank
open BankCreateWire BankCreateExtra BankCreateRoute
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key} {i j : Nat}

open BankCreateTerms BankCreateFresh BankSetupMap BankObserved
open CreateMargin (payer domainPtr dst system)
variable {w post : SvmState} {b : UInt8}
open BankMarginStart
variable (h : Context s p xs len e keys)
include h

theorem start (ok : CreateWire.entry p s = .ok () post) : Start xs len := by
  have fits := BankCreateExtra.required h.bank.wire h.bank.selector ok
  have cnt : xs.length = 4 := fits.1
  rw [route h.bank.wire h.bank.selector fits] at ok
  simp only [body,CreateMargin.parts,bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨_,paid,_⟩ := ok
  exact ⟨fits,(BankCreateFresh.required h.bank.wire (by omega : 2 < xs.length)
    (by omega : 3 < xs.length) paid).1⟩

theorem mapping (sh : Start xs len) :
    CreateSingle.Mapping s (CreateMargin.args s (payer p xs) (OwnerPair.message p xs))
      (payer p xs) (dst p xs) (system p xs) (OwnerPair.program p xs len)
      (CreateMargin.buf s) 3 1698 e (row s p xs 0) (row s p xs 2) (row s p xs 3)
      (CreateMargin.seeds (row s p xs 0) (number s p xs len)) := by
  have cnt : xs.length = 4 := sh.1.1
  have input := fresh h.bank.wire (by omega : 2 < xs.length) (by omega : 3 < xs.length) sh.2
  exact BankRegSearch.mapping h.bank.wire input (h.service sh) (initial s) rfl
    (area (Nat.le_trans (by decide) h.room) _ _) (by decide)

theorem window (sh : Start xs len) (op : opened s w p xs len b) :
    BankRegWindow.Window s w p xs len 2 := by
  have cnt : xs.length = 4 := sh.1.1
  have call := (h.frame sh b w op).1
  exact BankRegWindow.afterCall h.bank.wire (by omega) (by decide) sh.2.1.payer sh.2.1.dst
    (n := 1698) (by decide) call.stack call.keep

theorem required (ok : CreateWire.entry p s = .ok () post) : Shape xs (receiver s p xs len) len := by
  have sh := start h ok
  have cnt : xs.length = 4 := sh.1.1
  rw [route h.bank.wire h.bank.selector sh.1] at ok
  obtain ⟨b,w,op,last⟩ := (CreateMargin.run (mapping h sh).input (domainPtr p xs)
    (OwnerPair.message p xs) post).mp ok
  simp only [CreateMargin.complete,Create.domainRecord,bind_ok_iff,OwnerContext.one] at last
  obtain ⟨_,⟨_,check,_⟩,_⟩ := last
  exact ⟨sh,BankRegMiddle.fieldAt h.bank.wire (by omega : 2 < xs.length) (by decide : 0 < 1)
    (by decide) (window h sh op) (BankObserved.header check).1⟩

variable (sh : Shape xs (receiver s p xs len) len)
include sh

theorem table : Table s p xs len := ⟨h.bank.wire.wire,h.bank.wire.low,unique sh⟩

theorem readback (op : opened s w p xs len b) :
    CreateMarginRead.Readback w (payer p xs) (domainPtr p xs) (dst p xs) (OwnerPair.program p xs len)
      (OwnerPair.message p xs) e (row s p xs 0) (row s p xs 1)
      (number s p xs len) (mode s p xs len) := by
  have cnt : xs.length = 4 := sh.1.1.1
  have wide : 13 ≤ len.toNat := sh.1.1.2
  have tab := table h sh
  have idx : 2 < xs.length := by omega
  have win := window h sh.1 op
  have img := BankRegMiddle.view h.bank.wire idx (by decide : 0 < 1) (by decide) win
    sh.2.original (h.bank.passive 1 (by omega) sh.2.original sh.2.owner)
  obtain ⟨call,level⟩ := h.frame sh.1 b w op
  have room := h.room
  have input := BankCreateTerms.payload h.bank.wire h.bank.selector sh.1.1
  have cap := BankRegSpace.gap tab cnt (n := 1698) (by decide) (by omega)
  have below := call.stack
  have data := (bound tab idx).data
  have base := (bound tab idx).base
  have lo := tab.below
  refine ⟨⟨img,by rw [BankTable.size,sh.2.width],?_,by omega,h.lookup sh b w op⟩,
    BankRegSpace.bodyBytes tab cnt (initial s) call (by decide) (tag := CreateMargin.tag) rfl
      (by simp [CreateMarginStore.fields,Wire.width]) input,?_,?_,.inr (key tab (by decide) idx),
    .inr (key tab (by decide) idx),.inl cap.tail,
    Nat.le_trans below (pay tab (by omega)),Nat.le_trans below (pay tab idx),
    before tab (by decide) idx,before tab (by decide) idx⟩
  · rw [← h.bank.id]
    exact win.id
  · have high := cap.tail
    change (AccountView.dataPtr (accPtr p xs 2)).toNat + 1698 ≤ (OwnerPair.message p xs+8).toNat at high
    omega
  · unfold dst
    omega

end Program.BankMarginRead
