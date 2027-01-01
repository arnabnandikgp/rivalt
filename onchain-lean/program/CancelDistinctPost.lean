import CancelDistinctMove

namespace Program.CancelDistinctPost
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CancelAliasWindow (Window)
open CancelAliasMask (Original)
variable {s t v w bank : SvmState} {ctx p len q : Ptr}
variable {xs : List SerializedAccSpec} {m : Nat}
open BankTable (descriptor)
open CollectTable (input)
variable {i : Ptr} {raw : Raw}
open AccountView (dataPtr)
open CancelDistinctWindow (Passive)
open CancelPriorInput (Input)
variable {layout : Raw}
open CancelGateInput (rows)
open CancelIsolatedIndex (cursor)
open CancelIsolatedBank (position)
variable {e : Governance.Env} {post : SvmState}
open GovernInput (after)
open CancelMovementSlot (changed)
open PlacementMemberSource (Source)
variable {j : Nat} {y : SvmState}
open CancelDistinctRecord (Fixed)
variable {source : SvmState}
variable {held next : Ptr}
open CancelFinishCommit (update)

theorem renewed (fixed : CancelGateInput.Input s p xs len e)
    (win : Window s w p xs len ctx m) (hi : ctx.toNat+424 ≤ 0x400000000)
    (pass : Passive xs) (space : 864 ≤ w.stackSp.toNat)
    (lt : 7+i.toNat < xs.length) (orig : (descriptor xs (7+i.toNat)).isDup = false)
    (src : Source w ctx (dataPtr (cursor p xs i)) (position s p xs i))
    (op : CancelSlot.change (dataPtr (cursor p xs i)+53) held w = .ok () t)
    (run : update ctx q (dataPtr (accPtr p xs 5)) (dataPtr (cursor p xs i))
      (dataPtr (accPtr p xs 3)) next t = .ok next y) :
    CancelIsolatedIndex.Original xs := by
  obtain ⟨write,_,level⟩ := CancelMovementSlot.slot src.data src.size op
  have wide : (changed (position s p xs i) held).data.length = (descriptor xs (7+i.toNat)).dataLen.toNat :=
    (CancelMovementSlot.preserved src.size held).1.trans (src.size.symm.trans BankTable.size)
  have depth : 864 ≤ t.stackSp.toNat := by rw [level];exact space
  have after := CancelDistinctDebit.renewed win.view.bank win.view.frame lt orig write wide
    win hi level (by omega)
  have im := CancelGateInput.images fixed
  have data := CancelDistinctDebit.fixed win.view.bank win.view.frame lt orig write wide
    (j:=5) (by omega) (raw:=(rows s p xs).exec) im.exec.bytes
    (fixed.original _ (by decide)) BankTable.size
  have lay := CancelDistinctDebit.fixed win.view.bank win.view.frame lt orig write wide
    (j:=3) (by omega) (raw:=(rows s p xs).layout) im.layout.bytes
    (fixed.original _ (by decide)) BankTable.size
  have h : Fixed (input t) p xs (dataPtr (accPtr p xs 5)) (rows s p xs).exec :=
    ⟨by exact ⟨data.fits,data.data⟩,im.execSize,BankTable.size.symm.trans im.execSize,
      fixed.original _ (by decide),rfl,CancelEntryBounds.low 5 (by decide) fixed⟩
  have scale : t.readU64 (dataPtr (accPtr p xs 3)+46) = word (rows s p xs).layout 46 :=
    OwnerRead.wordAt lay 46 (by have := im.layoutSize;omega)
  obtain ⟨v,arrive,seq⟩ := CancelRenewUpdate.split.mp run
  exact CancelDistinctMove.original h after hi pass (by omega)
    (CancelMovementSlot.source src op) scale arrive (CancelSequenceResult.complete seq)

end Program.CancelDistinctPost
