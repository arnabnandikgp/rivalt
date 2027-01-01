import PlacementAliasMask

namespace Program.PlacementAliasSlot
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open PlacementBankInput (slots rows)
open PlacementBankStep (Ready)
open PlacementBankTail (count)
open PlacementSeekMask (Original AtKey)
open PlacementPackedCheck (step)
open PlacementPackedTrailer (rev answer)
open CollectSequence (bind)
open AccountImage (KeyAt)
variable {s t u v w z : SvmState} {p len height mask i q pid id clock : Ptr}
    {xs : List SerializedAccSpec} {e : Governance.Env} {k : Key} {used : Nat}

open PlacementChosen (cursor)
open PlacementBankWitness (index)
open PlacementTickPass (position)
open PlacementPositionRule (address)
open PlacementPositionRoute (start request page)
open PlacementPackedDecision (scratch)
open PlacementBranchStart (buffer)
open PlacementBankOrder (branch)
open PlacementContext (base state)
open BankTable (descriptor record)
open CollectTable (input)
variable {ip : Raw} {b : UInt8} {ctx : Ptr} {a y : SvmState} {m n : Nat}

/-- The data-account premise applies to original slots only. Duplicate
markers can refer to either a fixed account or an earlier witness. -/
def Passive (xs : List SerializedAccSpec) :=
  ∀ j, 10 ≤ j → j < xs.length → (descriptor xs j).isDup = false → (descriptor xs j).isExecutable = 0

structure Selected (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (i : Ptr) (ip : Raw) : Prop where
  hit : AtKey s p xs (key (rows s p xs).exec 10) i
  im : Image (input s) (cursor p xs i) ip
  width : ip.data.length = 157

theorem image (bank : BankObserved.Input s p xs len) (sel : Selected s p xs i ip) (f : Frame s t used) :
    Image t (cursor p xs i) ip :=
  after (CollectTable.image sel.im bank.low) f

variable (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e true) (pass : Passive xs)
include h ready pass

theorem selected (fr : Frame s t used) (op : index p len xs t = .ok i u) :
    Selected s p xs i (record s p xs (10+i.toNat)) := by
  have im := PlacementBankInput.images (PlacementRawEntry.input h ready.1)
  have target := AccountImage.asKey (after im.exec fr).bytes 10 (by rw [im.execSize];decide)
  unfold index at op
  simp only [PlacementExtras.index,bind_ok_iff,require_ok_iff,pure_ok_iff,
    Bool.and_eq_true,bne_iff_ne] at op
  obtain ⟨r,v,search,_,_,⟨⟨nz,_⟩,rfl⟩,a,w,skip,_,_,check,rfl,_⟩ := op
  obtain ⟨rfl,hit⟩ := PlacementSeekMask.selected h.bank fr ready.1.1 target nz search
  have right := PlacementSeekWindow.advance h.bank fr (n:=count xs-r) (i:=10) rfl (Nat.le_of_lt hit.1)
  rw [right] at skip
  cases skip
  have off := pass _ (by omega) hit.1 hit.2.1
  have data := BankWithdrawalSlot.image h.bank hit.1 hit.2.1 off
  have later := CollectTable.moved (BankWithdrawalSlot.stable h.bank fr) data
  have tag := (PlacementTable.position later (keyAfter im.program fr).bytes.data).mp check
  exact ⟨hit,data,tag.1.2.2.2.1⟩

omit ready pass in
theorem addressFrame (sel : Selected s p xs i ip) (fr : Frame s v used)
    (room : 112 ≤ v.stackSp.toNat) (op : address p len xs i v = .ok () w) : Frame v w 112 :=
  (PlacementPositionFind.checked (pid:=OwnerPair.program p xs len)
    (m:=keyPtr (accPtr p xs 7)) (a:=position p xs i) room
    (image h.bank sel fr).info.address).frame w op

end Program.PlacementAliasSlot
