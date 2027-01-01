import PlacementAliasWindow

namespace Program.PlacementAliasTick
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

open PlacementAliasSlot (Passive Selected)
open PlacementContext (Pointers)
open MakerClock (ptr stamp)
open PlacementBankClock (Read)
open PlacementRequestRoute (prepare check post)
variable {rt : StartRule.Runtime} {prior : Ptr}

open PlacementAliasPage (Window Enter)
open PlacementMemberKeep (Local)
variable {r dst acc : Ptr} {raw : Raw}

open PlacementAliasWindow (localStep advance pick)
variable {pagePtr cell : Ptr}

theorem read (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e true) (pass : Passive xs)
    (win : Window s t p len xs ctx m) (room : 128 ≤ t.stackSp.toNat)
    (ok : Tick.page ctx r dst t = .ok pagePtr u) :
    Window s u p len xs ctx (m+128) ∧
    ∃ raw : Raw, raw.data.length = 4393 ∧ BytesAt u pagePtr raw.data ∧
      0x400000000 ≤ pagePtr.toNat := by
  rw [TickSelect.splitOp,bind_ok_iff] at ok
  obtain ⟨⟨buf,pid⟩,v,found,next⟩ := ok
  have hi := win.hi
  have top := s.stackSp.toNat_lt
  obtain ⟨rfl,rfl,fr,k,key,_⟩ := PlacementTickFind.found room win.lo (by omega) found
  rw [bind_ok_iff] at next
  obtain ⟨acc,w,look,check⟩ := next
  obtain ⟨later,raw,im⟩ := pick h ready pass (advance win fr) key look
  have lo := later.lo
  have cap : s.stackSp.toNat ≤ 0x400000000 := h.bank.low
  obtain ⟨rfl,rfl,sz⟩ := PlacementTickFind.result im (by omega) check
  exact ⟨later,raw,sz,(CollectTable.image im (by omega)).bytes,im.above⟩

theorem cellFrame (sz : raw.data.length = 4393) (data : BytesAt t pagePtr raw.data)
    (above : t.stackSp.toNat ≤ pagePtr.toNat) (room : 112 ≤ t.stackSp.toNat)
    (op : Tick.cellAt pagePtr dst t = .ok cell u) : Frame t u 112 := by
  have i := PlacementTickCell.bound op
  obtain ⟨v,fr,run⟩ := TickInspect.selected data sz above room i (m:=dst) (UInt8.ofNat_toNat).symm
  obtain ⟨_,_,rfl,rfl⟩ := (run _ _).mp op
  exact fr

end Program.PlacementAliasTick
