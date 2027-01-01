import BackstopReleaseResolve

namespace Program.BackstopReleasePayment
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
open BackstopReleaseResolve (expected denied resolve)
open LaneEndStages (payIfDue)
open LaneEndCredit (unit)

variable (h : Prefix s p len xs rt f rest)
include h

variable (fr : Frame s t 712)
    (ctx : LaneEndLedgerView.Context s t p len n (ptr p xs 1) (slots p len xs).pid xs
      712 f.margin.raw (env rt) rt.env.derive)
    (pos : 0 < (amount x prev).toNat)
    (lo : 5 < i) (hi : i < xs.length) (rs : (record s p xs i).data.length = 100)

include fr ctx pos

omit h in
theorem missing (no : LaneEndLedgerView.request (env rt) rt.env.derive f.margin.raw (tail s p xs) = none)
    (a : Ptr) :
    Resolution s p len xs f none (debit (slots p len xs) n a x prev t) := by
  obtain ⟨e,u,err,trace,_⟩ := (LaneEndCashLookup.refused ctx).mp no
  have yes : amount x prev > 0 := UInt64.lt_iff_toNat_lt.mpr pos
  change LaneEndResidual.ledger (slots p len xs).b n (dataPtr (slots p len xs).m)
    (slots p len xs).pid t = _ at err
  exact .inr ⟨e,u,by rw [debit,payIfDue,ite_eq_left yes,GovernRole.assoc,fail err],.inl ⟨rfl,trace.trans fr.trace⟩⟩

include lo hi rs
theorem payment (yes : LaneEndLedgerView.request (env rt) rt.env.derive f.margin.raw (tail s p xs) = some cash)
    (tms : Terms (record s p xs i) (state f (funded (record s p xs i) cash)) x prev) :
    Resolution s p len xs f (expected f (funded (record s p xs i) cash) n)
      (debit (slots p len xs) n (ptr p xs i) x prev t) := by
  obtain ⟨j,u,lj,hj,rfl,call,sub,addr,im⟩ := LaneEndCashLookup.selected ctx yes
  have frame : Frame s u 808 := compose fr sub
  have lay : LaneEndLedger.Layout u (ptr p xs 1) (ptr p xs j) f.margin.raw (record s p xs j) :=
    ⟨(data h frame).margin.image,h.typed.margin,im.image,im.size,.inl (by
      rw [←h.typed.margin,←h.ms];exact apart h (by omega) hj)⟩
  have eq : payIfDue (slots p len xs).m (slots p len xs).b n (slots p len xs).pid (amount x prev) t =
      LaneEndPay.credit (ptr p xs 1) (ptr p xs j) (amount x prev) u := LaneEndStages.payment pos call addr
  have value := (LaneEndCarry.calculated (k:=false) (paid:=ledger (record s p xs j)) tms).1
  have facts := LaneEndPayment.receipt lay pos
  unfold debit
  cases op : LaneEndPay.credit (ptr p xs 1) (ptr p xs j) (amount x prev) u with
  | err e v =>
    rw [op,LaneEndPayment.Receipt,value] at facts
    rw [fail (eq.trans op)]
    refine denied tms.nonzero ?_ rfl (facts.2.2.1.trans frame.trace)
    rintro ⟨_,paid,zero|cap⟩
    · rw [value,zero] at pos;omega
    · exact facts.1 ⟨paid,cap⟩
  | ok r v =>
    cases r
    rw [op,LaneEndPayment.Receipt,value] at facts
    obtain ⟨cap,paid,ok,effect,_⟩ := facts
    rw [bind (eq.trans op)]
    have start := BackstopReleaseCharge.charge h (z:=funded (record s p xs i) (record s p xs j))
      frame lj hj rfl im.size effect (LaneEndCharge.stable _ _ _ _ _ _ op) ok cap
    exact resolve h start lo hi rs tms rfl

end Program.BackstopReleasePayment
