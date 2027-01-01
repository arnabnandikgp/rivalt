import CancelLookupQuiet
import CancelDispatchResult
import CancelRightsTime

namespace Program.CancelLookupLoaded
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open IndividualRead (Codec terms)
open PackedBytes (atOffset)
open AccountImage (KeyAt asKey asByte keyEq)
open CollectSequence (bind refused)
variable {s t u v : SvmState} {p len height q m r a out : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {market ma rec row : Raw} {k : Key} {bump : UInt8}

open CancelGateInput (slots rows)
open PlacementOrderAccount (Valid)
open PlacementBranchStart (buffer prepared)
open CancelLookupLink (Identity Linked)
variable {used : Nat}

open CancelLookupInput (first Prepared tail)

open CancelLookupDecision (Ready)
open CancelLookupFind (answer)
variable {rt : StartRule.Runtime}

/-- Agreement is required only for the address query reached after
ownership, length and stored-order decoding all succeed. The ID seed
comes from the stored order even if the instruction has extra bytes. -/
def Agrees (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Governance.Env) (rt : StartRule.Runtime) :=
  let y := rows s p xs
  Prepared e y → answer t p len xs =
    rt.find (IndividualIdentity.seeds y.ma.account.key y.order)

def Accepted (e : Governance.Env) (rt : StartRule.Runtime) (y : CancelGateBank.Rows) :=
  Valid y.order e.runtime.clearing false ∧
    IndividualIdentity.Identified rt y.ma.account.key y.order ∧ Linked y.order y.exec y.market

theorem policy (agreement : Agrees s t p xs len e rt) :
    Ready s t p xs len e ↔ Accepted e rt (rows s p xs) := by
  constructor
  · rintro ⟨pre,margin,ver,found,link⟩
    exact ⟨pre.1,⟨pre.2,margin,ver,(agreement pre).symm.trans found⟩,link⟩
  · rintro ⟨valid,⟨codec,margin,ver,found⟩,link⟩
    exact ⟨⟨valid,codec⟩,margin,ver,(agreement ⟨valid,codec⟩).trans found,link⟩

/-- Readback at the returned state. The entry and address scratch are
below all order, execution and signed instruction bytes. -/
structure Loaded (s u : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) : Prop where
  frame : Frame s u 560
  image : BytesAt u (dataPtr (accPtr p xs 6)) (rows s p xs).order.data
  size : (rows s p xs).order.data.length = 390
  codec : Codec (rows s p xs).order
  room : terms (rows s p xs).order+57 ≤ (rows s p xs).order.data.length
  id : loadU64 (dataPtr (accPtr p xs 6)) 42 u = .ok (word (rows s p xs).order 42) u
  margin : KeyAt u (dataPtr (accPtr p xs 6)+10) (rows s p xs).ma.account.key
  financial : KeyAt u (dataPtr (accPtr p xs 6)+50) (key (rows s p xs).exec 10)
  market : (u.readU32 (dataPtr (accPtr p xs 6)+148)).toNat =
    Wire.read (rows s p xs).market.data 42 4
  expirySlot : (u.readU64 (dataPtr (accPtr p xs 6)+181)).toNat =
    Wire.read (rows s p xs).order.data 181 8
  expiryTime : (u.readU64 (dataPtr (accPtr p xs 6)+189)).toBitVec.toInt =
    RiskWire.signed (rows s p xs).order.data 189 8
  revision : loadU64 (OwnerPair.message p xs) 8 u =
    .ok (CancelShape.revision (BankWire.message s p xs len)) u

theorem loaded (h : CancelGateInput.Input s p xs len e)
    (fmt : CancelShape.Format (BankWire.message s p xs len) false)
    (valid : Ready s t p xs len e) (fr : Frame s u 560) : Loaded s u p len xs := by
  obtain ⟨⟨dest,codec⟩,margin,_,_,link⟩ := valid
  have im := (CancelLookupInput.image h fr dest).bytes
  have size : (rows s p xs).order.data.length = 390 := dest.2.2.2
  obtain ⟨high,msg,_⟩ := BankLayout.instruction h.wire h.low
  have signed := OwnerScratch.keepInput msg high (below fr)
  refine ⟨fr,im,size,codec,by rw [size];exact IndividualRead.room codec,?_,?_,?_,?_,
    read64 im 181 (by omega),OwnerDelegate.signedRead (read64 im 189 (by omega)),
    CancelShape.readRevision signed fmt⟩
  · rw [loadU64_ok_iff]
    exact ⟨(OwnerRead.wordAt im 42 (by omega)).symm,rfl⟩
  · rw [← margin]
    exact asKey im 10 (by omega)
  · rw [← link.1]
    exact asKey im 50 (by omega)
  · exact (read32 im 148 (by omega)).trans link.2

end Program.CancelLookupLoaded
