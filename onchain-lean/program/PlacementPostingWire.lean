import PlacementPostingFrame
import PlacementWireReceipt
import ReleaseSlot

namespace Program.PlacementPostingWire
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

open PlacementPositionRoute (request)
open PlacementBankTail (count)
open PlacementBranchStart (endArgs)
open PlacementContext (base state)
open CollectSequence (bind)
variable {ctx slot now prior : Ptr}

open PlacementBankTail (rest)
open PlacementTickPass (position tick)
open LaneCashLeg (inspect spent)
open PlacementContextView (Known)
open PlacementRequestPass (Stable)
variable {w : SvmState}

open PlacementSiteGate (Prepared)
open PlacementRequestRoute (prepare post)
open PlacementRequestTerms (Valid)
open PlacementMemberDecision (kind)

open PlacementWireImage (Bank)
variable {msg : Bytes} {y : PlacementBank.Rows}

theorem market (ok : Valid e msg y ip prior) :
    Wire.read msg 63 4 = Wire.read (ip.data.drop 53) 0 4 := by
  have a : Wire.read (msg.drop 28) 35 4 = Wire.read y.market.data 42 4 :=
    ok.2.2.2.2.2.2.2.2.1.1.2.2.2.2
  have d : Wire.read ip.data 53 4 = Wire.read y.market.data 42 4 :=
    ok.2.2.2.2.2.2.2.1.2.1.2.2.2.2.1
  have eq := a.trans d.symm
  rw [Wire.read,Wire.read,List.drop_drop] at eq
  rw [Wire.read,Wire.read,List.drop_zero]
  exact eq

theorem rates (ok : Valid e msg y ip prior) : ActivateBounds.Valid y.risk :=
  ok.2.2.2.2.2.2.2.1.1.2.2.2.2.2.2.2.2.2

variable (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e true) (tail : Tail xs keys)
    (chosen : Chosen s p xs e i ip)
include h ready tail chosen

theorem bounds :
    0x400000000 ≤ (position p xs i + 53).toNat ∧
    (position p xs i + 53).toNat + 96 < 2^64 := by
  have index := (List.getElem?_eq_some_iff.mp chosen.2.1).1
  rw [PlacementBankTail.length] at index
  have lt : 10+i.toNat < xs.length := by omega
  obtain ⟨_,lo,_,_,hi⟩ := BankLayout.slot h.bank.wire (BankTable.member lt)
    (tail.original _ (by omega) lt)
  change 0x400000000 ≤ (cursor p xs i).toNat at lo
  have first : (position p xs i).toNat = (cursor p xs i).toNat+88 :=
    u64_add_ofNat_toNat_noWrap (k:=88) (by unfold cursor;omega)
  have initial := (PlacementChosen.located h ready tail
    (show Frame s s 0 from ⟨rfl,fun _ _ => rfl,rfl⟩) chosen).2
  have fit : (position p xs i).toNat + ip.data.length ≤ 2^64 := initial.bytes.fits
  have size : ip.data.length = 157 := chosen.2.2.2.2.2.1
  have eq : (position p xs i+53).toNat = (position p xs i).toNat+53 :=
    u64_add_ofNat_toNat_noWrap (k:=53) (by omega)
  omega

theorem bank (fr : Frame s v used) (space : 192 ≤ v.stackSp.toNat)
    (ok : Valid e (BankWire.message s p xs len) (rows s p xs) ip prior) :
    Bank v (position p xs i+53) (dataPtr (slots p xs len).risk) (OwnerPair.message p xs)
      (ip.data.drop 53) (BankWire.message s p xs len) (rows s p xs).risk := by
  have im := PlacementBankInput.images (PlacementRawEntry.input h ready.1)
  have pos := (PlacementChosen.located h ready tail fr chosen).2
  have size : ip.data.length = 157 := chosen.2.2.2.2.2.1
  have src := (ReleaseSlot.source pos.bytes pos.above size).1
  rw [Nat.mul_zero,Nat.add_zero,ReleaseSlot.tail] at src
  obtain ⟨hi,image,_⟩ := BankLayout.instruction h.bank.wire h.bank.low
  have risk := after im.risk fr
  have lev := fr.level
  exact ⟨space,src.image,by rw [List.length_drop,size];decide,src.above,
    OwnerScratch.keepInput image hi (below fr),PlaceShape.fits ok.1,by omega,
    risk.bytes,im.riskSize,rates ok,risk.above,market ok⟩

end Program.PlacementPostingWire
