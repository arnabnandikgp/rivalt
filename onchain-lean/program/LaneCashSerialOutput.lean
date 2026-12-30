import LaneCashReadback

namespace Program.LaneCashSerialOutput
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts terms)
open LaneCashPlan (Plan)
open LaneCashHost (commit)
open LaneCashOutcome (margin updated)
open LaneCashFinalState (Committed)
open LaneCashReceipt (Allowed)
open BankWithdrawalTable (tailRows)
open BankWithdrawalLayout (zone)
open BankTable (records)
open BankWire (message)
open LaneCashSerial (fixedRows Input table Started)
open LaneCashProvisional (Shape)
open LaneCashGeometry (Sizes sizes)
open LaneCashSerialInput (data)
open LaneCashWriteSet (writes)
open BankRetain (Preserved)
open LaneCashRevisions (book)
open LaneCashReadback (readTail)
variable {s u z : SvmState} {ctx : Ptr} {a : Accounts} {plan : Plan} {out : Venue.Tick.Change}
    {ma pos lane : Ptr} {rt : LaneCashHost.Runtime} {p len : Ptr} {xs : List SerializedAccSpec}
    {keys : Nat → Key} {i used : Nat} {h : Input s p len xs keys}

theorem lengthM (shape : Shape a) :
    (margin a plan).data.length = a.margin.data.length := by
  have len := shape.margin
  rw [margin,LaneEndField.len (by rw [LaneEndField.len (by omega)];omega),
    LaneEndField.len (by omega)]

theorem lengthL (shape : Sizes a) :
    (book a).data.length = a.lane.data.length := by
  rw [book,LaneEndCounter.next,LaneEndField.len (by rw [shape.lane];decide)]

theorem front (h : Input s p len xs keys) (shape : Sizes (fixedRows s p xs))
    (keep : Preserved s u p xs len writes)
    (done : Committed (zone (table h) keys) z u ctx (accPtr p xs 3) (accPtr p xs 5)
      (accPtr p xs 4) (data p xs 8) (fixedRows s p xs) (tailRows s p xs) plan out)
    (locLen : out.location.length = 27) :
    fixedRows u p xs = updated (fixedRows s p xs) plan out.location := by
  have many := h.enough
  have same (i : Nat) (lt : i < 9) (no : ¬writes i) := keep.sameRecord i (by omega) no
  have ma := BankCashImage.updated (s:=s) (i:=3) done.marginData
    ((lengthM shape.shape).trans BankTable.size)
  have lane := BankCashImage.updated (s:=s) (i:=4) done.laneData
    ((lengthL shape).trans BankTable.size)
  have pos := BankCashImage.updated (s:=s) (i:=5) done.positionData
    ((LaneCashCopy.size shape.shape plan).trans (shape.shape.position.symm.trans BankTable.size))
  have exec := BankCashImage.updated (s:=s) (i:=8) done.recordData
    ((LaneCashRecordFields.size shape.shape locLen).trans
      (shape.shape.execution.symm.trans BankTable.size))
  simp only [fixedRows,same 0 (by decide) (by unfold writes;decide),
    same 1 (by decide) (by unfold writes;decide),same 2 (by decide) (by unfold writes;decide),
    same 6 (by decide) (by unfold writes;decide),same 7 (by decide) (by unfold writes;decide),
    ma,lane,pos,exec]
  rfl

theorem readback (init : Started s z p len ctx xs keys rt.venue used h)
    (ok : Allowed rt (fixedRows s p xs) (tailRows s p xs) (message s p xs len) plan out)
    (done : Committed (zone (table h) keys) z u ctx (accPtr p xs 3) (accPtr p xs 5)
      (accPtr p xs 4) (data p xs 8) (fixedRows s p xs) (tailRows s p xs) plan out) :
    Preserved s u p xs len writes ∧
    records u p xs =
      (commit rt.venue (fixedRows s p xs) plan (terms (message s p xs len)) out).rows := by
  have shape := sizes ok.1
  have planOk := ok.2.2.2.1
  have placed := (LaneCashReceipt.allows.mp ok).2.1
  have keep := BankRetain.preserve (table h) (LaneCashWriteSet.only init shape planOk done)
  refine ⟨keep,?_⟩
  rw [LaneCashSerial.full h.enough,front h shape keep done (LaneCashRecordFields.location placed),
    readTail h planOk placed done.sizes done.data]
  rfl

end Program.LaneCashSerialOutput
