import CrossApproval
import FirmSuffix

namespace Program.PlacementIndividualPrefix
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlaceBinding (Route generation)
open CrossApproval (revision)
open IndividualIdentity (Identified seeds)
open IndividualPrior (Matches Prior)
open PackedBytes (atOffset)
open AccountImage (KeyAt)
open CollectSequence (bind)
open RouteAccepted (Images)
variable {s t : SvmState} {p len a b x m r d u k q dest aux slot now out gen : Ptr}
    {msg : Bytes} {signing market ma rec risk st row : Raw} {actor address : Key}
    {bump : UInt8} {rt : StartRule.Runtime} {prepare : SolanaM Ptr}

/-- Insertion changes the count at offset 150 and can move every slot.
All margin reads after preparation end before that count. -/
def header (ma : Raw) : Raw := {ma with data := ma.data.take 150}

theorem same :
    RouteRule.Valid msg signing market (header ma) rec risk actor gen slot.toNat now.toBitVec.toInt ↔
    RouteRule.Valid msg signing market ma rec risk actor gen slot.toNat now.toBitVec.toInt := by
  have h : (header ma).data.take 150 = ma.data.take 150 := by simp [header,List.take_take]
  unfold RouteRule.Valid RouteRule.Authority RouteRule.Current key byte word
  rw [FirmSuffix.readEq h 42 32 (by decide),FirmSuffix.readEq h 109 32 (by decide),
    FirmSuffix.readEq h 149 1 (by decide),FirmSuffix.readEq h 79 1 (by decide),
    FirmSuffix.readEq h 141 8 (by decide),FirmSuffix.readEq h 101 8 (by decide)]

structure Kept (s : SvmState) (p a b x m r d q : Ptr) (msg : Bytes)
    (signing market ma rec risk row : Raw) (actor : Key) : Prop where
  im : BytesAt s p msg
  h : Images s a b x m r d signing market (header ma) rec risk actor
  order : BytesAt s q row.data

variable (c : Kept s p a b x m r d q msg signing market ma rec risk row actor)
include c

theorem route (fmt : PlaceShape.Format msg false) :
    RouteCheck.verify (p+28) a b x m r d gen slot now s = .ok () t ↔
      RouteRule.Valid (msg.drop 28) signing market ma rec risk actor gen slot.toNat now.toBitVec.toInt ∧
      t = s := by
  rw [RouteRule.result (RouteAccepted.placement c.im fmt c.h),same]

theorem aggregate : loadU64 m 91 s = .ok (word ma 91) s := by
  have size := c.h.marginSize
  have ok : (header ma).data.take 150 = ma.data.take 150 := by simp [header,List.take_take]
  have eq : s.readU64 (m+91) = word (header ma) 91 := OwnerRead.wordAt c.h.parent 91 (by omega)
  unfold word at eq
  rw [FirmSuffix.readEq ok 91 8 (by decide)] at eq
  change SvmStep.ok (s.readU64 (m+91)) s = _
  rw [eq];rfl

end Program.PlacementIndividualPrefix
