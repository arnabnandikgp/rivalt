import CancelTogetherRule
import CancelOncePacked

namespace Program.CancelTogetherBank
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open CancelGateInput (rows)
open MakerClock (stamp)
open CancelIsolatedIndex (Original)
open CancelEntryReached (Reached)
variable {s t u post : SvmState} {p len height tail : Ptr} {xs : List SerializedAccSpec}
variable {e : Governance.Env}
variable {i : Nat}

open CancelSealPage (data)
open CollectTable (input)

def writes (ix : Nat) := ix = 4 ∨ ix = 5 ∨ ix = 6

theorem away {m r a : Ptr} {ma rec old : Raw}
    (h : CancelCrossPostInput.Input s m r i ma rec a tail old)
    (j : Ptr) (parent : ¬inSpanNat m 1698 j) (execution : ¬inSpanNat r 124 j)
    (order : ¬inSpanNat a 390 j) :
    CancelCrossFrame.Outside m r i j ∧ CancelCrossPostRow.Outside tail j := by
  have pos := h.cross.pos
  have active := h.cross.active
  have cap := h.cross.cap
  have width := IndividualRead.room h.codec
  have fit := h.row.fits
  rw [h.length] at fit
  have off : tail.toNat = a.toNat+IndividualRead.terms old := by
    rw [h.offset,PackedBytes.atOffset,u64_add_ofNat_toNat_noWrap (by omega)]
  unfold inSpanNat at parent execution order
  unfold CancelCrossFrame.Outside CancelCrossStage.Unchanged CancelCrossPostRow.Outside
  exact ⟨⟨⟨by omega,by omega⟩,by omega,by omega⟩,by omega,by omega⟩

theorem preserve (h : CancelGateRaw.Runtime s p xs len e)
    (got : Reached s t u p len height tail xs e false)
    (original : Original xs)
    (src : CancelCrossPostInput.Input (stamp u) (data p xs 4) (data p xs 5) i
      (rows s p xs).ma (rows s p xs).exec (data p xs 6) tail (rows s p xs).order)
    (keep : ∀ j : Ptr, (stamp u).stackSp.toNat ≤ j.toNat →
      CancelCrossFrame.Outside (data p xs 4) (data p xs 5) i j →
      CancelCrossPostRow.Outside tail j → post.mem j = (stamp u).mem j) :
    BankRetain.Preserved (input s) post p xs len writes := by
  have f := got.fixed.bank.input
  have table : BankTable.Table (input s) p xs len := by
    refine ⟨BankWithdrawalSlot.input h.bank,Nat.le_refl _,?_⟩
    intro j hi
    by_cases ge : 7 ≤ j
    · exact original j ge hi
    · exact f.original j (by omega)
  apply BankRetain.preserve table
  intro j ge free
  have high : 0x400000000 ≤ j.toNat := ge
  have low : s.stackSp.toNat ≤ 0x400000000 := h.bank.low
  have level := got.fixed.bank.frame.level
  have parent := free 4 f.ma.index (.inl rfl)
  have execution := free 5 f.exec.index (.inr (.inl rfl))
  rw [f.ma.width] at parent
  rw [f.exec.width] at execution
  have order : ¬inSpanNat (data p xs 6) (rows s p xs).order.data.length j := by
    change ¬inSpanNat _ (BankTable.record s p xs 6).data.length _
    rw [BankTable.size]
    exact free 6 f.many (.inr (.inr rfl))
  rw [src.length] at order
  obtain ⟨a,b⟩ := away src j parent execution order
  exact (keep j (by omega) a b).trans (got.fixed.bank.frame.keep j (by omega))

end Program.CancelTogetherBank
