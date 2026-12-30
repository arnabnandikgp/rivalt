import LaneEndRoute

namespace Program.LaneEndSigned
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open CashAccounts MakerDynamic GovernInput GovernCheck
variable {o b a m l q p pid len : Ptr} {owner budget reg : Raw}
    {e : FirmRule.Env} {xs : List SerializedAccSpec} {keys : Nat → Key} {id : Key}
open LaneEndAddresses
open MakerExitLookup (regKey regResult marginResult)
open MakerExitHeader (checkReg)
open MakerExitRequest (registrationSeeds marginSeeds)
open FirmWriteRule (laneSeeds)
open LaneEndAuthority (BudgetOK RegOK LaneOK PosOK Rights env)
open BankTable (record descriptor)
variable {i used : Nat}
open LaneEndFront ( rights prepare)
open LaneEndCompare (allowed)
open LaneEndResponse (witnesses forecast)
open BankTable (records)
open LaneEndOutcome (Receipt)
variable {find : List Bytes → Option Key} {ix : Bytes} {n : Ptr} {k : Bool} {z : LaneEndWitness.Extra} {op : SolanaM Unit}
open LaneEndBankRows (Prefix ptr)
open LaneEndPostSetup (execute)
open BankWire (message)
open LaneEndAdmission (Rejected)
variable (input : BankObserved.Input s p xs len)

open LaneEndRoute (call)

theorem fewRecords {rows : List Raw} (few : rows.length < 6) :
    LaneEndHost.prepare e find ix rows = none := by
  unfold LaneEndHost.prepare
  split
  · simp at few
    omega
  · rfl

theorem wrongSelector (bad : ¬ ∃ k, ix.take 8 = selector k) :
    LaneEndHost.prepare e find ix (records s p xs) = none := by
  have first : ix.take 8 ≠ selector true := fun eq => bad ⟨true,eq⟩
  have second : ix.take 8 ≠ selector false := fun eq => bad ⟨false,eq⟩
  unfold LaneEndHost.prepare
  split
  · simp [first,second,guard]
  · rfl

def original (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (e : FirmRule.Env)
    (find : List Bytes → Option Key) (keys : Nat → Key) :=
  6 ≤ xs.length → LaneEndInvoke.Context s p len (OwnerPair.program p xs len) xs e find keys

include input

theorem selected (ctx : original s p len xs e find keys)
    (many : 6 ≤ xs.length) (tag : (message s p xs len).take 8 = selector k) :
    Receipt s p len xs e find (message s p xs len) (LaneEnd.entry p s) := by
  rw [LaneEndRoute.tagged input many tag]
  exact LaneEndInvoke.complete (ctx many) tag (LaneEndRoute.count input many)

theorem complete (ctx : original s p len xs e find keys) :
    Receipt s p len xs e find (message s p xs len) (LaneEnd.entry p s) := by
  by_cases many : 6 ≤ xs.length
  · by_cases tag : ∃ k, (message s p xs len).take 8 = selector k
    · obtain ⟨k,eq⟩ := tag
      exact selected input ctx many eq
    · obtain ⟨c,err⟩ := LaneEndRoute.wrong input many tag
      exact LaneEndAdmission.receipt (LaneEndAdmission.absent (wrongSelector tag)) err rfl
  · have few : (records s p xs).length < 6 := by rw [BankTable.count];omega
    exact LaneEndAdmission.receipt (LaneEndAdmission.absent (fewRecords few))
      (LaneEndRoute.few input (by omega)) rfl

variable (ctx : original s p len xs e find keys)
include ctx

theorem accepted :
    (∃ rows logs, LaneEndHost.run e find (message s p xs len) (records s p xs) = some (rows,logs)) ↔
      ∃ post, LaneEnd.entry p s = .ok () post ∧
        LaneEndOutcome.Committed s post p len xs e find (message s p xs len) :=
  LaneEndOutcome.accepted (complete input ctx)

theorem refused :
    LaneEndHost.run e find (message s p xs len) (records s p xs) = none ↔
      ∃ c post, LaneEnd.entry p s = .err c post ∧
        traceOf post = traceOf (OwnerTriple.logged s
          (LaneEndHost.attempted e find (message s p xs len) (records s p xs))) ∧
        OwnerReceipt.visible s (LaneEnd.entry p s) = s :=
  LaneEndOutcome.refused (complete input ctx)

end Program.LaneEndSigned
