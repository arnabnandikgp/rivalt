import BankCashDirect

namespace Program.BankCashImage
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankCashWire
variable {n cursor : Ptr}
open BankCashShape BankCashView
open CashEntry CashPlan
variable {b : Balances}
open BankCashAdmission CashEffects

def writes (i : Nat) := i = 2 ∨ i = 3 ∨ i = 6 ∨ i = 7

theorem updated {bs : Bytes} (im : BytesAt post (AccountView.dataPtr (accPtr p xs i)) bs)
    (size : bs.length = (descriptor xs i).dataLen.toNat) :
    BankTable.record post p xs i = {BankTable.record s p xs i with data := bs} := by
  have eq := BankWire.readback _ _ _ im
  rw [size] at eq
  exact congrArg (fun a => {BankTable.record s p xs i with data := a}) eq

variable (h : Profile s p xs len r keys w) (cnt : xs.length = 9)
    (sh : Shape xs (receiver s p xs len))
    (eff : Effect s post (layout p xs len) (dataRows s p xs) n w b)
include h cnt sh eff

theorem preserve : BankRetain.Preserved s post p xs len writes := by
  have tab : Table s p xs len := ⟨h.wire.wire,h.wire.low,fun _ hi => original sh (by omega)⟩
  apply BankRetain.preserve tab
  intro j hi free
  have m := free 2 (by omega) (by simp [writes])
  have l := free 3 (by omega) (by simp [writes])
  have v := free 6 (by omega) (by simp [writes])
  have a := free 7 (by omega) (by simp [writes])
  rw [sh.margin.width] at m
  rw [sh.ledger.width] at l
  rw [sh.token.vault.size] at v
  rw [sh.token.wallet.size] at a
  exact eff.keep j hi m l v a

theorem postRows :
    records post p xs = CashWire.apply (rows (dataRows s p xs)) b := by
  have im := linked h (by omega) sh
  have unchanged := (preserve h cnt sh eff).sameRecord
  have m := updated (s := s) (i := 2) eff.margin (by
    have sz := im.ms
    rw [CashStore.margin,length64,length64,sz,sh.margin.width]
    · omega
    · rw [length64 _ _ _ (by omega)];omega)
  have l := updated (s := s) (i := 3) eff.ledger
    ((ledgerReadback _ _ im.ls).1.trans sh.ledger.width.symm)
  have v := updated (s := s) (i := 6) eff.vault (by
    have sz := im.vs
    rw [length64 _ _ _ (by omega),sz,sh.token.vault.size])
  have a := updated (s := s) (i := 7) eff.wallet (by
    have sz := im.ws
    rw [length64 _ _ _ (by omega),sz,sh.token.wallet.size])
  rw [BankDomainDecision.rows post p cnt]
  simp only [BankAuthority.row,m,l,v,a,unchanged 0 (by omega) (by simp [writes]),
    unchanged 1 (by omega) (by simp [writes]),unchanged 4 (by omega) (by simp [writes]),
    unchanged 5 (by omega) (by simp [writes]),unchanged 8 (by omega) (by simp [writes])]
  rfl

end Program.BankCashImage
