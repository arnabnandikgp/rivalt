import CancelRights
import BankCancellation
import RouteRule

namespace Program.CancelRightsRead
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CancelRights (keeper)
open CollectSequence (bind)
open BankMandate (active decodeAt)
variable {s : SvmState} {x m now : Ptr} {ma : Raw} {actor : Key} {time : Int}
    {corrected ended : Bool}

def allowed (corrected : Bool) (ma : Raw) (actor : Key) (time : Int) :=
  actor == key ma 42 || (actor == key ma 109 &&
    (byte ma 149 &&& (if corrected then 2 else 1)) != 0 &&
    decide (time < RiskWire.signed ma.data 141 8))

theorem direct :
    allowed corrected ma actor time = true ↔ actor = key ma 42 ∨
      active (decodeAt ma.data 109) actor time (if corrected then 2 else 1) := by
  simp only [allowed,Bool.or_eq_true,Bool.and_eq_true,beq_iff_eq,bne_iff_ne,decide_eq_true_eq,
    active,decodeAt,Nat.reduceAdd,key,byte,and_assoc]
  exact or_congr Iff.rfl (and_congr Iff.rfl and_comm)

/-- Match the bank's authority projections after the caller checks
the margin is an open trader account. -/
theorem bank (trader : byte ma 79 = 0) (live : byte ma 82 = 0) :
    allowed corrected ma actor time =
      if corrected then BankCancellation.direct ma actor time else BankUse.openOrder ma actor time := by
  cases corrected <;> simp [allowed,BankCancellation.direct,BankUse.openOrder,
    BankUse.permitted,trader,live]

variable (signer : AccountImage.KeyAt s x actor)
    (im : BytesAt s m ma.data) (len : 150 ≤ ma.data.length)
include signer im len

theorem authority :
    CancelRights.authorized corrected x m now s = .ok (allowed corrected ma actor now.toBitVec.toInt) s := by
  have owner : pubkeyEq x (m+42) s = .ok (actor == key ma 42) s :=
    FundReportInput.same signer (AccountImage.asKey im 42 (by omega))
  have delegate : pubkeyEq x (m+109) s = .ok (actor == key ma 109) s :=
    FundReportInput.same signer (AccountImage.asKey im 109 (by omega))
  have expiry : (s.readU64 (m+141)).toBitVec.toInt = RiskWire.signed ma.data 141 8 :=
    OwnerDelegate.signedRead (read64 im 141 (by omega))
  have flags : s.readU8 (m+149) = byte ma 149 := AccountImage.asByte im 149 len
  have signed : Fund.signedLess now (s.readU64 (m+141)) =
      decide (now.toBitVec.toInt < RiskWire.signed ma.data 141 8) := by
    apply Bool.eq_iff_iff.mpr
    rw [FundFresh.less,expiry,decide_eq_true_eq]
  rw [CancelRights.authorized,bind owner,bind delegate,bind (RouteRule.wordLoad ..),
    bind (RouteRule.byteLoad ..),flags,signed]
  rfl

theorem branch :
    keeper corrected x m now ended s =
      .ok (!(allowed corrected ma actor now.toBitVec.toInt) && !ended) s := by
  rw [keeper,bind (authority signer im len)]
  rfl

end Program.CancelRightsRead
