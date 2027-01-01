import PlacementIndividualRoute
import PlacementIndividualBookSequence

namespace Program.PlacementIndividualSuffix
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open PlacementBankInput (slots rows)
open PlacementBranchStart (endArgs)
open PlacementBankTail (count)
open PlacementMarketMove (slot)
open PlacementIndividualBookSequence (Ready Posted run)
open PlacementIndividualBookFunds (opening)
open PlacementIndividualBookDecision (Admitted)
open PlacementPostingPrice (fee)
open PlaceBinding (generation)
open CrossApproval (revision)
open IndividualRead (terms)
open CollectSequence (bind refused)
variable {s t u v w z : SvmState} {p len height ctx prior used total : Ptr}
    {xs : List SerializedAccSpec} {rt : StartRule.Runtime} {i : Nat}
    {old ma rec : Raw} {raw msg : Bytes} {actor : Key}

theorem status (im : BytesAt s p old.data) (width : old.data.length = 390)
    (codec : IndividualRead.Codec old) :
    loadU8 (p+201+44*(s.readU32 (p+197)).toUInt64) 56 s =
      .ok (byte old (terms old+56)) s := by
  have num : (s.readU32 (p+197)).toNat = IndividualRead.count old := read32 im 197 (by omega)
  have bound := IndividualRead.room codec
  rw [← width] at bound
  rw [UInt64.mul_comm,IndividualRead.address,num]
  exact RestingBalance.status im bound

def Inputs (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (i : Nat)
    (ma rec old : Raw) (raw msg : Bytes) (rt : StartRule.Runtime) (actor : Key)
    (prior total : Ptr) :=
  let x := slots p xs len
  Ready s (dataPtr x.ma) (dataPtr x.exec) (dataPtr x.order) (OwnerPair.message p xs)
    (keyPtr x.ma) (keyPtr x.actor) i ma rec old raw msg rt actor prior total

def finish (p len : Ptr) (xs : List SerializedAccSpec) (i : Nat) (ma old : Raw)
    (msg : Bytes) (prior total used : Ptr) :=
  let x := slots p xs len
  run (dataPtr x.ma) (dataPtr x.exec) (dataPtr x.order) (OwnerPair.message p xs)
    (keyPtr x.ma) (keyPtr x.actor) i ma old msg prior total (PlacementExtras.complete (count xs) used)

theorem settle (h : Inputs v p len xs i ma rec old raw (BankWire.message s p xs len)
    rt actor prior total) (used : Ptr) :
    let msg := BankWire.message s p xs len
    PlacementIndividualRoute.commit p len xs (endArgs s p xs len) prior used
      (slot (dataPtr (slots p xs len).ma) i) (word ma 91) total v =
      if revision msg = 0xffffffffffffffff then .err 6025 v
      else finish p len xs i ma old msg prior total used v := by
  let msg := BankWire.message s p xs len
  let ix := OwnerPair.message p xs
  let dst := dataPtr (slots p xs len).order
  have data : BytesAt v dst old.data := h.order.image
  have im : BytesAt v ix msg := h.sources.message
  have fits : 152 ≤ msg.length := PlaceShape.fits h.fmt
  have width := h.size
  have rev : loadU64 (endArgs s p xs len) 0 v = .ok (revision msg) v := by
    rw [loadU64_ok_iff,UInt64.add_zero]
    exact ⟨(PlaceTerms.atWord im _ h.fmt.2.2).symm,rfl⟩
  have id : loadU64 dst 42 v = .ok (word old 42) v := by
    exact congrArg (fun a => SvmStep.ok a v) (OwnerRead.wordAt data 42 (by omega))
  have gen : loadU64 ix 108 v = .ok (generation msg) v := by
    exact congrArg (fun a => SvmStep.ok a v) (PlaceTerms.atWord im 108 (by omega))
  have bump : loadU8 dst 9 v = .ok (byte old 9) v := by
    rw [RouteRule.byteLoad]
    exact congrArg (fun a => SvmStep.ok a v) (AccountImage.asByte data 9 (by omega))
  have fx : loadU64 ix 84 v = .ok (fee msg) v := by
    exact congrArg (fun a => SvmStep.ok a v) (PlaceTerms.atWord im 84 (by omega))
  have amount := (PlacementIndividualBookFunds.retained h.priorOk).1
  have guard : SolanaM.require (decide (prior ≤ word ma 91)) 6013 v = .ok () v :=
    (require_ok_iff ..).mpr ⟨decide_eq_true (UInt64.le_iff_toNat_le.mpr (by omega)),rfl⟩
  dsimp only
  rw [PlacementIndividualRoute.commit,bind rev,bind id,bind gen,bind bump,
    bind (RouteRule.intLoad ..),bind (status data width h.valid.1)]
  by_cases full : revision msg = 0xffffffffffffffff
  · rw [ite_eq_left full,refused (show SolanaM.require (revision msg != 0xffffffffffffffff) 6025 v =
        .err 6025 v by rw [full];rfl)]
  · rw [ite_eq_right full,bind (show SolanaM.require (revision msg != 0xffffffffffffffff) 6025 v =
        .ok () v by rw [bne_iff_ne.mpr full];rfl),bind guard,bind fx]
    rfl

end Program.PlacementIndividualSuffix
