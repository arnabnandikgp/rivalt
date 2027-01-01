import PlacementIndividualBank
import PlacementLegacyFind

namespace Program.PlacementIndividualImages
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open PlacementBankInput (slots rows)
open PlacementBankStep (Ready)
open PlacementBankTail (Tail rest count)
open PlacementBranchStart (endArgs buffer prepared)
open PlacementBankClock (Read)
open MakerClock (ptr stamp)
open CollectSequence (bind refused)
open CollectRows (Book)
open AccountImage (KeyAt)
open PlacementIndividualFrame (Layout)
open PlacementIndividualLink (Environment)
open PlacementIndividualCallback (Input)
variable {s t u v w z : SvmState} {p len height ctx prior : Ptr}
    {xs : List SerializedAccSpec} {e : Governance.Env} {rt : StartRule.Runtime}
    {keys : Nat → Key} {dir : RiskWire.Directory} {map : Nat → RiskWire.Keys}
    {k : Key} {bump : UInt8} {n : Nat}

open PlacementIndividualBank (book Located)
open PlacementLegacyFind (answer)
variable {aux : Ptr}

def Images (s t : SvmState) (p len aux : Ptr) (xs : List SerializedAccSpec)
    (rt : StartRule.Runtime) (bump : UInt8) :=
  let x := slots p xs len
  let y := rows s p xs
  Input t rt (OwnerPair.message p xs) len (dataPtr x.sig) (dataPtr x.market)
    (keyPtr x.actor) (dataPtr x.ma) (dataPtr x.exec) (dataPtr x.risk) (dataPtr x.status)
    (keyPtr x.ma) (dataPtr x.order) (keyPtr x.order) aux bump (BankWire.message s p xs len)
    y.sig y.market y.ma y.exec y.risk y.status y.order y.actor.account.key

def seeds (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  IndividualIdentity.seeds (rows s p xs).ma.account.key (rows s p xs).order

variable (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e false)
include h ready

theorem images (fr : Frame s t n) (key : KeyAt t aux k)
    (found : rt.find (seeds s p xs) = some (k,bump)) :
    Images s t p len aux xs rt bump := by
  have fixed := PlacementRawEntry.input h ready.1
  have im := PlacementBankInput.images fixed
  have actor := PlacementBankInput.slot fixed (i:=0) (by decide)
  have order := after ((PlacementBankInput.slot fixed (i:=9) (by decide)).image h.bank.low
    ready.2.2.2.2.1) fr
  obtain ⟨high,msg,_⟩ := BankLayout.instruction h.bank.wire h.bank.low
  refine ⟨OwnerScratch.keepInput msg high (below fr),(BankWire.length ..).symm,?_,
    im.maSize,im.execSize,im.marketSize,(after im.status fr).bytes,im.statusSize,im.riskSize,
    order.bytes,ready.2.2.2.2.2,(keyAfter im.ma.info.address fr).bytes.data,
    order.info.address.bytes.data,k,found,key⟩
  exact ⟨(after im.sig fr).bytes,(after im.market fr).bytes,
    (keyAfter actor.info.address fr).bytes.data,(after im.ma fr).bytes,
    (after im.exec fr).bytes,(after im.risk fr).bytes,Nat.le_of_eq im.sigSize.symm,
    by rw [im.marketSize];decide,by rw [im.maSize];decide,Nat.le_of_eq im.execSize.symm,
    by rw [im.riskSize];decide⟩

end Program.PlacementIndividualImages
