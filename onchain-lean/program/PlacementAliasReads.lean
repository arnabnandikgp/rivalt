import PlacementAliasPrepare

namespace Program.PlacementAliasReads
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

open PlacementRequestImage (Reads Entry)
open PlacementRequestRoute (Terms)
variable {slot now : Ptr}

variable (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e true)
include h ready

theorem reads (sel : Selected s p xs i ip) (fr : Frame s u used) : Reads s u p len xs i ip := by
  have fixed := PlacementRawEntry.input h ready.1
  have im := PlacementBankInput.images fixed
  have actor := PlacementBankInput.slot fixed (i:=0) (by decide)
  have page := PlacementBankInput.slot fixed (i:=9) (by decide)
  obtain ⟨high,msg,_⟩ := BankLayout.instruction h.bank.wire h.bank.low
  refine ⟨OwnerScratch.keepInput msg high (below fr),?_,
    after (page.image h.bank.low ready.2.2.2.2.1) fr,
    PlacementAliasSlot.image h.bank sel fr⟩
  exact ⟨(after im.sig fr).bytes,(after im.market fr).bytes,
    (keyAfter actor.info.address fr).bytes.data,(after im.ma fr).bytes,
    (after im.exec fr).bytes,(after im.risk fr).bytes,Nat.le_of_eq im.sigSize.symm,
    by rw [im.marketSize];decide,by rw [im.maSize];decide,Nat.le_of_eq im.execSize.symm,
    by rw [im.riskSize];decide⟩

/-- Only the address bytes actually returned by the page lookup are needed
to extract the callback's risk and market checks. No claim about the
runtime's derivation service is made here. -/
theorem entry (rt : StartRule.Runtime) (facts : Enter s t u p len xs ctx i ip b) :
    ∃ observed, Entry s t u p len xs i ip observed b := by
  obtain ⟨_,_,win⟩ := facts.window
  obtain ⟨msg,route,page,pos⟩ := reads h ready facts.selected win.frame
  obtain ⟨k,target,_⟩ := facts.key
  have im := PlacementBankInput.images (PlacementRawEntry.input h ready.1)
  refine ⟨{rt with find := fun _ => some (k,b)},?_⟩
  exact ⟨msg,(BankWire.length ..).symm,route,im.maSize,im.execSize,im.marketSize,
    (after im.status win.frame).bytes,im.statusSize,im.riskSize,page.bytes,ready.2.2.2.2.2,
    (keyAfter im.ma.info.address win.frame).bytes.data,page.info.address.bytes.data,
    pos.info.address.bytes.data,pos.bytes,facts.selected.width,k,rfl,target⟩

end Program.PlacementAliasReads
