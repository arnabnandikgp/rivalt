import BackstopReleaseCharge

namespace Program.BackstopReleaseStages
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open AccountView (keyPtr dataPtr)
variable {s t u v w : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row}
open Governance (asBytes field)
open LaneEndRule (State settle room)
open LaneEndWitness (Extra)
open BackstopReleaseRule
variable {f : Fixed} {z : Extra} {y : State} {slot : UInt64}
open BackstopReleaseRoute (Slots slots)
open BackstopReleasePair (first second allowance retire returned capOut posOut)
open BackstopReleaseUpdate (fewer)
open LaneEndFrame (At)
open LaneEndWire (set writeMargin writePos writeBudget)
open LaneEndFunding (credited drained Funded)
open LaneEndSerialize (emptyCash)
open LaneEndCarry (result)
open LaneEndCredit (Ledger pay)
open OwnerDual (Both)
open CollectSequence (bind)
variable {q : Slots} {ma ca ip bu : Raw} {paid : Ledger}
open BackstopReleaseFrame (Layout Data Outside Effect Revised close preserve update)
open BackstopReleaseTransition (transition After Changed)
open LaneEndMovementFields (record)
open FundBuffer (Source)
open LaneEndBudgetFields (marginPrefix)
open LaneEndRule (decision checked changed)
open BackstopReleaseEvents (Ready)
open BackstopReleaseFinish (finalEvents emit)
open OwnerScratch (keepInput)
open BackstopReleaseTail (Setup Commit)
open BackstopReleaseRoute (remaining release)
open GovernInput (Frame keyAfter compose below)
open BankTable (record)
open BankWire (message)
open LaneEndBankRows (ptr)
open LaneEndLookup (tail)
variable {i j used : Nat} {row cash : Raw} {atoms : Ptr} {op : SolanaM Unit}
open BackstopReleasePrefix (Prefix layout setup data image apart)
open LaneEndMoney (credit)
open LaneEndCarry (Terms amount finalize)
open LaneEndAfterPay (allows pending Denied)
open LaneEndCounter (fits fail)
open LaneEndSelect (ownerOnly funded)
open LaneEndLedger (ledger)
open LaneEndCredit (limit)
variable {a b x prev : Ptr} {logs : List Bytes}
open BackstopReleasePosted (name Excludes Balances Posted kept different after skip)

open LaneEndStages (payIfDue paymentBind)
open LaneEndCarry (remainder count small)
open LaneEndResidualWrites (update)

def fraction (q : Slots) (n : Ptr) : SolanaM Unit := do
  let x ← loadU64 (dataPtr q.p) 149
  if x == 0 then
    SolanaM.require (n == 0) 6028
    return ()
  SolanaM.require ((← loadU16 (dataPtr q.m) 80) == 0) 6012
  let a ← inputAddr (← LaneEndResidual.residual q.b n (dataPtr q.m) q.pid) 100
  let prev ← loadU64 a 76
  SolanaM.require ((← loadU64 a 84) == 0 && prev < 1000000000000) 6013
  payIfDue q.m q.b n q.pid (amount x prev)
  finalize q.m q.p a x prev n

def finish (q : Slots) := BackstopRelease.finish q.m q.c q.p q.b
def lastStep (q : Slots) (n a x prev : Ptr) : SolanaM Unit := do
  finalize q.m q.p a x prev n
  finish q

def debit (q : Slots) (n a x prev : Ptr) : SolanaM Unit := do
  payIfDue q.m q.b n q.pid (amount x prev)
  lastStep q n a x prev

def rowStep (q : Slots) (n a x : Ptr) : SolanaM Unit := do
  let prev ← loadU64 a 76
  SolanaM.require ((← loadU64 a 84) == 0 && prev < 1000000000000) 6013
  debit q n a x prev

def query (q : Slots) (n x : Ptr) : SolanaM Unit := do
  let a ← inputAddr (← LaneEndResidual.residual q.b n (dataPtr q.m) q.pid) 100
  rowStep q n a x

theorem parts : BackstopRelease.fraction q.m q.p q.b n q.pid = fraction q n := by
  simp only [BackstopRelease.fraction,fraction,finalize,LaneEndResidualWrites.update,count,remainder,amount,small,
    GovernRole.assoc,paymentBind]
  rfl

theorem start (frac : s.readU64 (dataPtr q.p+149) = x) :
    release q n s =
      if x = 0 then (if n = 0 then finish q s else .err 6028 s)
      else if s.readU16 (dataPtr q.m+80) = 0 then query q n x s else .err 6012 s := by
  have readF : loadU64 (dataPtr q.p) 149 s = .ok x s := by rw [← frac];rfl
  have shard : loadU16 (dataPtr q.m) 80 s = .ok (s.readU16 (dataPtr q.m+80)) s := rfl
  simp only [release,parts,fraction,GovernRole.assoc,bind readF,beq_iff_eq]
  split
  · by_cases found : n = 0
    · rw [ite_eq_left found,beq_iff_eq.mpr found];rfl
    · rw [ite_eq_right found,Bool.eq_false_iff.mpr (mt beq_iff_eq.mp found)];rfl
  · simp only [GovernRole.assoc,bind shard]
    split
    · rename_i yes
      rw [beq_iff_eq.mpr yes];rfl
    · rename_i no
      rw [Bool.eq_false_iff.mpr (mt beq_iff_eq.mp no)];rfl

theorem priorStep (im : At s a 100 row) :
    rowStep q n a x s =
    if read row.data 76 16 < LaneEndCredit.unit then debit q n a x (s.readU64 (a+76)) s
    else .err 6013 s := by
  have lo : loadU64 a 76 s = .ok (s.readU64 (a+76)) s := rfl
  have hi : loadU64 a 84 s = .ok (s.readU64 (a+84)) s := rfl
  rw [rowStep,bind lo,bind hi]
  split
  · rename_i yes
    rw [(LaneEndPrior.valid im).1.mpr yes]
    rfl
  · rename_i no
    rw [Bool.eq_false_iff.mpr (mt (LaneEndPrior.valid im).1.mp no)]
    rfl

end Program.BackstopReleaseStages
