import PlacementAliasPricing
import PlacementAliasExitSettle

namespace Program.PlacementAliasComplete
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

open PlacementWireImage (Bank)
open PlacementAliasReads (entry reads)

open PlacementAliasRequest (Pricing)
open PlacementPostingRoute (assess route settle)
open CollectSequence (refused)
variable {total : Ptr}

open PlacementAliasPricing (bounds parts bank)
open PlacementWireReceipt (finish expected)

theorem priced (image : Bank v (position p xs i+53) (dataPtr (slots p xs len).risk)
    (OwnerPair.message p xs) (ip.data.drop 53) (BankWire.message s p xs len) (rows s p xs).risk)
    (op : assess p len xs i (word ip 45) prior v = .ok total w) :
    ∃ n, n ≤ 192 ∧ Frame v w n := by
  obtain ⟨a,n,_,hi,fr,call⟩ := PlacementWireReceipt.run image (word ip 45) prior
  unfold assess at op
  rw [op] at call
  cases q : expected (BankWire.message s p xs len) (ip.data.drop 53)
      (rows s p xs).risk (word ip 45) prior with
  | none => rw [q] at call;cases call
  | some pair =>
    rw [q] at call
    cases call
    exact ⟨n,hi,fr⟩

variable (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e true) (room : 2720 ≤ s.stackSp.toNat)
include h ready room

theorem posted (sel : Selected s p xs i ip) (bound : m ≤ 1888)
    (win : Window s v p len xs ctx m)
    (price : Pricing (BankWire.message s p xs len) (rows s p xs).risk ip)
    (op : post s p len xs mask i ctx prior v = .ok () u) : BankOriginal.Unique xs := by
  rw [parts h sel win.frame] at op
  split at op
  case isFalse => cases op
  rw [route,bind_ok_iff] at op
  obtain ⟨total,w,charge,settled⟩ := op
  have level := win.frame.level
  have im := bank h sel win.frame ready (by omega) price
  obtain ⟨n,cost,fr⟩ := priced im charge
  have later := advance win fr
  have depth := later.frame.level
  have hi := later.hi
  have cap : s.stackSp.toNat ≤ 0x400000000 := h.bank.low
  have fixed := PlacementBankInput.images (PlacementRawEntry.input h ready.1)
  have fits := fixed.exec.bytes.fits
  rw [fixed.execSize] at fits
  obtain ⟨low,fit⟩ := bounds sel
  have record : 0x400000000 ≤ (dataPtr (slots p xs len).exec).toNat :=
    (PlacementBankInput.slot (PlacementRawEntry.input h ready.1) (i:=8) (by decide)).high
  have done := PlacementAliasExitSettle.settled (by omega) later.lo (by omega)
    record fits low fit settled
  rw [later.countAt] at done
  exact PlacementSeekComplete.complete h.bank.wire ready later.marked done

theorem unique (rt : StartRule.Runtime) (pass : Passive xs) (rd : Read s t e)
    (run : branch p len xs true (ptr t) (stamp t) = .ok () u) : BankOriginal.Unique xs := by
  obtain ⟨mask,i,ip,ctx,b,a,facts,op⟩ := PlacementAliasPage.entered h ready pass rd (by omega) run
  obtain ⟨price,v,m,prior,limit,win,done⟩ :=
    PlacementAliasRequest.accepted h ready pass rt facts (by omega) op
  exact posted h ready room facts.selected limit win price done

end Program.PlacementAliasComplete
