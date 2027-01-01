import LaneEndRowBank

namespace Program.LaneEndOutput
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open CashAccounts GovernInput
open BankTable (descriptor record)
open AccountView (dataPtr keyPtr)
open LaneEndFrame LaneEndAdvance LaneEndTailKeys
variable {p len n pid : Ptr} {xs : List SerializedAccSpec} {i j used : Nat}
    {e : FirmRule.Env} {find : List Bytes → Option Key}

open LaneEndBankRows
open LaneEndCredit (Ledger pay limit)
open LaneEndLedger (ledger)
open LaneEndLookup (tail)
variable {atoms : Ptr} {cash row : Raw} {paid : Ledger} {v w : SvmState}

open LaneEndRule (State settle withdrawable)
open LaneEndCarryTail (base afterPayment)
open LaneEndAfterPay (Prepared Denied pending allows)
open LaneEndMoney (credit)
open LaneEndCarry (Terms amount)
variable {old : Ledger} {y : State} {k : Bool} {logs : List Bytes}
open LaneEndRowBank (Selected state rowOp due ready finish)
variable {budget : Raw} {x : State} {a c : Option Nat}

def outside (p : Ptr) (xs : List SerializedAccSpec) (q : Ptr) (idx : Option Nat) (size : Nat) :=
  ∀ z, idx = some z → ¬ inSpanNat (ptr p xs z) size q

structure Completed (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec)
    (a c : Option Nat) (x y : State) : Prop where
  allocation : BytesAt t (ptr p xs 1) (writeBudget (record s p xs 1) y).data
  margin : At t (ptr p xs 3) 1698 (writeMargin (record s p xs 3) y)
  book : At t (ptr p xs 4) 191 (writeLane (record s p xs 4) y)
  position : At t (ptr p xs 5) 157 (writePos (record s p xs 5) y)
  residual : ∀ i, a = some i → 5 < i ∧ i < xs.length ∧ (record s p xs i).data.length = 100 ∧
    At t (ptr p xs i) 100 (LaneEndPrior.output (record s p xs i) y.money.prior)
  balances : ∀ j, c = some j → 5 < j ∧ j < xs.length ∧ (record s p xs j).data.length = 76 ∧
    At t (ptr p xs j) 76 (LaneEndLedger.record (record s p xs j) y.money.ledger)
  keep : ∀ q : Ptr, s.stackSp.toNat ≤ q.toNat →
    ¬ inSpanNat (ptr p xs 1) 76 q → ¬ inSpanNat (ptr p xs 3) 1698 q →
    ¬ inSpanNat (ptr p xs 4) 191 q → ¬ inSpanNat (ptr p xs 5) 157 q →
    outside p xs q a 100 → outside p xs q c 76 → t.mem q = s.mem q
  trace : traceOf t = traceOf (OwnerTriple.logged s (LaneEndEvents.events s.slot
    (record s p xs 1) (record s p xs 3) (record s p xs 4) (record s p xs 5) x y))

theorem events (fr : traceOf t = traceOf s)
    (tr : traceOf w = traceOf (OwnerTriple.logged t (LaneEndEvents.events t.slot budget ma lane pos x y))) :
    traceOf w = traceOf (OwnerTriple.logged s (LaneEndEvents.events s.slot budget ma lane pos x y)) := by
  have stamp : t.slot = s.slot := congrArg (fun z => z.2.1) fr
  rw [tr,stamp,LaneEndTail.logs fr]

variable (h : Prefix s p len xs)
    (sel : Selected s t p xs i used)
include h sel

theorem skipped (out : LaneEndCarryTail.Output t w (ptr p xs 1) (ptr p xs i) (loc h)
    (record s p xs 1) (record s p xs 3) (record s p xs 4) (record s p xs 5) (record s p xs i)
    (state s p xs i old) y) :
    Completed s w p xs (some i) none (state s p xs i old) y := by
  have depth := sel.frame.level
  refine ⟨out.allocation,out.margin,out.book,out.position,?_,by simp,?_,events sel.frame.trace out.trace⟩
  · intro z eq
    cases eq
    exact ⟨sel.lo,sel.hi,sel.size,out.residual⟩
  · intro q high nb nm nl np nr _
    exact (out.outside q (by omega) nb nm nl np (nr i rfl)).trans (sel.frame.keep q high)

theorem posted (fr : GovernInput.Frame t u 96)
    (payment : LaneEndCharge.Paid s u v p xs (record s p xs 3) cash (due s t p xs i).toNat paid)
    (ok : settle (state s p xs i (ledger cash)) k = some y)
    (out : LaneEndCarryTail.Output v w (ptr p xs 1) (ptr p xs i) (loc h)
      (record s p xs 1) (record s p xs 3) (record s p xs 4) (record s p xs 5) (record s p xs i)
      (state s p xs i (ledger cash)) y) :
    ∃ j, record s p xs j = cash ∧ Completed s w p xs (some i) (some j) (state s p xs i (ledger cash)) y := by
  obtain ⟨j,lo,hi,eq,eff⟩ := payment.selected
  have initial := GovernInput.compose sel.frame fr
  have level := initial.level
  have depth := payment.level
  have size : (record s p xs j).data.length = 76 := eq ▸ payment.cashSize
  have kept := LaneEndPosted.preserved (LaneEndRowBank.charged h sel fr payment)
    eff.balances payment.cashSize (position h lo hi) (separated h sel.hi hi sel.size size) ok out
  refine ⟨j,eq,out.allocation,out.margin,out.book,out.position,?_,?_,?_,
    events (eff.quiet.trans initial.trace) out.trace⟩
  · intro z hit
    cases hit
    exact ⟨sel.lo,sel.hi,sel.size,out.residual⟩
  · intro z hit
    cases hit
    exact ⟨lo,hi,size,by rw [eq];exact kept⟩
  · intro q high nb nm nl np nr nc
    exact (out.outside q (by rw [depth];omega) nb nm nl np (nr i rfl)).trans
      ((eff.outside q nm (nc j rfl)).trans (initial.keep q high))

end Program.LaneEndOutput
