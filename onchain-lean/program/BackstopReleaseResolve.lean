import BackstopReleaseWritten

namespace Program.BackstopReleaseResolve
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
open BackstopReleaseStages (finish lastStep debit rowStep query)
open LaneEndAfterPay (silent)
variable {opt : Option Extra}
open BackstopReleaseBridge (Residual drainedImages ready separate)
variable {step : SvmStep Unit}
open BackstopReleaseWritten (written Written Resolution failed)
open LaneEndAfterPay (needs)

def expected (f : Fixed) (z : Extra) (n : Ptr) :=
  if n.toNat = LaneEndAfterPay.width (state f z) then some z else none

theorem denied (nz : (state f z).money.fraction ≠ 0)
    (no : ¬ ((state f z).money.residualSeq+1 < 2^64 ∧ allows (state f z)))
    (err : step = .err a t) (quiet : traceOf t = traceOf s) :
    Resolution s p len xs f (expected f z n) step := by
  have rejected : settle (state f z) false = none := by
    cases ok : settle (state f z) false with
    | none => rfl
    | some y => exact (no (needs nz ok)).elim
  have noLogs : failed f z = [] := by
    rw [failed,ite_eq_right nz,pending]
    split
    · rename_i h
      cases eq : pay (state f z).money.ledger (credit (state f z).money) with
      | none => rfl
      | some y => exact (no ⟨h.1,⟨y,eq⟩,h.2⟩).elim
    · rfl
  refine .inr ⟨a,t,err,?_⟩
  unfold expected
  split
  · exact .inr ⟨z,rfl,rejected,by rw [noLogs,OwnerTriple.noneLogged];exact quiet⟩
  · exact .inl ⟨rfl,quiet⟩

variable (h : Prefix s p len xs rt f rest) (paidIn : Posted s t p len xs f z paid)
    (lo : 5 < i) (hi : i < xs.length) (rs : (record s p xs i).data.length = 100)
include h paidIn lo hi rs

theorem resolve (tms : Terms (record s p xs i) (state f z) x prev)
    (selected : z.residual = name s p xs i) :
    Resolution s p len xs f (expected f z n)
      (lastStep (slots p len xs) n (ptr p xs i) x prev t) := by
  have pre := ready h paidIn lo hi rs
  have count := LaneEndCarry.length tms n
  unfold lastStep
  by_cases good : fits (record s p xs i) 92 ∧ LaneEndCarry.count n (amount x prev) = true
  · have width := count.mp good.2
    have seq : (state f z).money.residualSeq+1 < 2^64 := by rw [←tms.seq];exact good.1
    have fund : Funded f.margin.raw f.position.raw (state f z).money paid :=
      ⟨h.typed.margin,h.typed.position,rfl,rfl,.inr ⟨tms.valid,seq⟩,paidIn.paidOk,paidIn.limitOk⟩
    obtain ⟨u,op,log⟩ := LaneEndCarryLog.committed pre tms good.1 good.2 false paid
    rw [bind op,expected,ite_eq_left (show n.toNat = LaneEndAfterPay.width (state f z) from width)]
    obtain ⟨keys,im⟩ := drainedImages h paidIn lo hi log
    rcases BackstopReleaseTail.receipt (layout h) keys im fund with
      ⟨yes,v,post,out⟩|⟨no,e,v,err,tr⟩
    · exact .inl ⟨z,_,v,rfl,yes,post,written h paidIn lo hi rs log tms selected out⟩
    · refine .inr ⟨e,v,err,.inr ⟨z,rfl,no,?_⟩⟩
      have eq : pay (state f z).money.ledger (credit (state f z).money) = some paid := paidIn.paidOk
      rw [failed,ite_eq_right tms.nonzero,pending,ite_eq_left (And.intro seq fund.fits),eq]
      exact tr.trans (log.trace.trans (LaneEndTail.logs paidIn.trace))
  · obtain ⟨e,u,err,_,tr,_⟩ := LaneEndCarryLog.refused pre tms good
    have bad := tr.trans paidIn.trace
    rw [fail err]
    by_cases matchCount : n.toNat = LaneEndAfterPay.width (state f z)
    · exact denied tms.nonzero (fun yes => good ⟨by rw [fits,tms.seq];exact yes.1,
        count.mpr matchCount⟩) rfl bad
    · exact .inr ⟨e,u,rfl,.inl ⟨ite_eq_right matchCount,bad⟩⟩

end Program.BackstopReleaseResolve
