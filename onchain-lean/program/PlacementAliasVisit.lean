import PlacementAliasTick

namespace Program.PlacementAliasVisit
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

theorem passed (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e true) (pass : Passive xs)
    (win : Window s t p len xs ctx m) (room : 240 ≤ t.stackSp.toNat)
    (op : TickBefore.indexed ctx r t = .ok () u) :
    Window s u p len xs ctx (m+240) := by
  rw [TickPriorPage.splitOp,bind_ok_iff,OwnerContext.one] at op
  obtain ⟨z,check,loaded⟩ := op
  have same : z = t := by
    simp only [TickPriorPage.gate,bind_ok_iff,loadU8_ok_iff,loadU64_ok_iff,require_ok_iff] at check
    grind
  subst z
  obtain ⟨ptr,v,c,w,lookup,cell,_,_,rfl⟩ := (TickPriorPage.cell ..).mp loaded
  have cap : s.stackSp.toNat ≤ 0x400000000 := h.bank.low
  have hi := win.hi
  have top : ctx.toNat+424 ≤ 0x400000000 := by omega
  have saved := localStep win (PlacementMemberKeep.save t ctx r top)
  obtain ⟨afterLookup,row,sz,data,high⟩ := PlacementAliasTick.read h ready pass saved
    (by change 128 ≤ t.stackSp.toNat;omega) lookup
  have lev := win.frame.level
  have level := afterLookup.frame.level
  have fr := PlacementAliasTick.cellFrame sz data (by omega) (by omega) cell
  have last := localStep (advance afterLookup fr) (PlacementMemberKeep.pointer w ctx ptr top)
  exact last

end Program.PlacementAliasVisit
