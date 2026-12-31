import PlacementContextPass
import PackedApproval

namespace Program.PlacementRequestImage
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open PlacementBankInput (slots rows)
open PlacementBankStep (Ready)
open PlacementBankTail (Tail)
open PlacementChosen (cursor Chosen)
open PlacementBranchStart (buffer)
open PlacementContextData (Inputs)
open MakerClock (ptr stamp)
variable {s t u v z : SvmState} {p len height mask i : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {rt : StartRule.Runtime} {keys : Nat → Key} {k : Key} {b : UInt8}
    {ip : Raw} {used : Nat}

def Reads (s u : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (i : Ptr) (ip : Raw) :=
  let x := slots p xs len
  let y := rows s p xs
  BytesAt u (OwnerPair.message p xs) (BankWire.message s p xs len) ∧
  RouteAccepted.Images u (dataPtr x.sig) (dataPtr x.market) (keyPtr x.actor)
    (dataPtr x.ma) (dataPtr x.exec) (dataPtr x.risk) y.sig y.market y.ma y.exec y.risk
    y.actor.account.key ∧
  Image u x.order y.order ∧ Image u (cursor p xs i) ip

def Entry (s t u : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (i : Ptr)
    (ip : Raw) (rt : StartRule.Runtime) (b : UInt8) :=
  let x := slots p xs len
  let y := rows s p xs
  PackedApproval.ImagesAt u rt (OwnerPair.message p xs) len (dataPtr x.sig) (dataPtr x.market)
    (keyPtr x.actor) (dataPtr x.ma) (dataPtr x.exec) (dataPtr x.risk) (dataPtr x.status)
    (keyPtr x.ma) (keyPtr (cursor p xs i)) (dataPtr (cursor p xs i)) (dataPtr x.order)
    (keyPtr x.order) (buffer (stamp t)) b (BankWire.message s p xs len)
    y.sig y.market y.ma y.exec y.risk y.status y.order ip y.actor.account.key

variable (h : PlacementRawEntry.Runtime s p xs len e) (ready : Ready s p xs len height e true)
    (tail : Tail xs keys) (chosen : Chosen s p xs e i ip)
include h ready tail chosen

theorem reads (fr : Frame s u used) : Reads s u p len xs i ip := by
  have fixed := PlacementRawEntry.input h ready.1
  have im := PlacementBankInput.images fixed
  have actor := PlacementBankInput.slot fixed (i:=0) (by decide)
  have page := PlacementBankInput.slot fixed (i:=9) (by decide)
  obtain ⟨high,msg,_⟩ := BankLayout.instruction h.bank.wire h.bank.low
  refine ⟨OwnerScratch.keepInput msg high (below fr),?_,
    after (page.image h.bank.low ready.2.2.2.2.1) fr,
    (PlacementChosen.located h ready tail fr chosen).2⟩
  exact ⟨(after im.sig fr).bytes,(after im.market fr).bytes,
    (keyAfter actor.info.address fr).bytes.data,(after im.ma fr).bytes,
    (after im.exec fr).bytes,(after im.risk fr).bytes,Nat.le_of_eq im.sigSize.symm,
    by rw [im.marketSize];decide,by rw [im.maSize];decide,Nat.le_of_eq im.execSize.symm,
    by rw [im.riskSize];decide⟩

theorem entry (facts : Inputs s t z u p len xs e mask i k b)
    (service : rt.find = e.derive)
    (derived : e.derive (PackedRule.pageSeeds (rows s p xs).ma ip (byte (rows s p xs).order 106)) =
      some (k,b)) : Entry s t u p len xs i ip rt b := by
  obtain ⟨msg,route,page,pos⟩ := reads h ready tail chosen facts.frame
  have im := PlacementBankInput.images (PlacementRawEntry.input h ready.1)
  exact ⟨msg,(BankWire.length ..).symm,route,im.maSize,im.execSize,im.marketSize,
    (after im.status facts.frame).bytes,im.statusSize,im.riskSize,page.bytes,ready.2.2.2.2.2,
    (keyAfter im.ma.info.address facts.frame).bytes.data,page.info.address.bytes.data,
    pos.info.address.bytes.data,pos.bytes,chosen.2.2.2.2.2.1,k,by rw [service];exact derived,
    facts.address⟩

end Program.PlacementRequestImage
