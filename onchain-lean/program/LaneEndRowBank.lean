import LaneEndPosted

namespace Program.LaneEndRowBank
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

abbrev state (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (i : Nat) (old : Ledger) :=
  base (record s p xs 1) (record s p xs 3) (record s p xs 4) (record s p xs 5) (record s p xs i) old

abbrev fraction (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  word (record s p xs 5) 149

abbrev prior (t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (i : Nat) :=
  t.readU64 (ptr p xs i+76)

abbrev due (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (i : Nat) :=
  amount (fraction s p xs) (prior t p xs i)

abbrev rowOp (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (i : Nat) (n pid : Ptr) (k : Bool) :=
  LaneEndStages.rowStep (accPtr p xs 3) (accPtr p xs 5) (ptr p xs i) (fraction s p xs) n pid >>=
    fun _ => LaneEndSteps.tail (ptr p xs 1) (accPtr p xs 3) (accPtr p xs 4) (accPtr p xs 5) k

abbrev finish (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (i : Nat) (n : Ptr) (k : Bool) :=
  afterPayment (ptr p xs 1) (accPtr p xs 3) (accPtr p xs 4) (accPtr p xs 5)
    (ptr p xs i) (fraction s p xs) (prior t p xs i) n k

abbrev ready (s v : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (i : Nat)
    (h : Prefix s p len xs) (old paid : Ledger) :=
  Prepared v (ptr p xs 1) (accPtr p xs 3) (accPtr p xs 4) (accPtr p xs 5) (ptr p xs i)
    (loc h) (record s p xs 1) (record s p xs 3) (record s p xs 4) (record s p xs 5)
      (record s p xs i) old paid

structure Selected (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (i used : Nat) : Prop where
  frame : GovernInput.Frame s t used
  lo : 5 < i
  hi : i < xs.length
  size : (record s p xs i).data.length = 100
  valid : read (record s p xs i).data 76 16 < LaneEndCredit.unit
  nonzero : read (record s p xs 5).data 149 8 ≠ 0
  space : 776 < t.stackSp.toNat
  align : t.stackSp.toNat%8 = 0
  live : byte (record s p xs 5) 44 = 0

variable (h : Prefix s p len xs)
    (sel : Selected s t p xs i used)
include h sel

theorem extra : At t (ptr p xs i) 100 (record s p xs i) :=
  ⟨image h sel.frame sel.hi,sel.size⟩

theorem terms (old : Ledger) :
    Terms (record s p xs i) (state s p xs i old) (fraction s p xs) (prior t p xs i) :=
  ⟨sel.nonzero,LaneEndSigns.wordNat _ _,(LaneEndPrior.valid (extra h sel)).2 sel.valid,rfl,rfl,sel.valid⟩

theorem value (old : Ledger) : (due s t p xs i).toNat = credit (state s p xs i old).money :=
  (LaneEndCarry.calculated (k:=false) (paid:=old) (terms h sel old)).1

theorem step (n pid : Ptr) (k : Bool) : rowOp s p xs i n pid k t =
    (LaneEndCharge.debit p xs n pid (due s t p xs i) >>= fun _ => finish s t p xs i n k) t := by
  rw [rowOp,LaneEndStages.priorStep (extra h sel),ite_eq_left sel.valid]

theorem skip (zero : credit (state s p xs i old).money = 0) (n pid : Ptr) (k : Bool) :
    rowOp s p xs i n pid k t = finish s t p xs i n k t ∧ ready s t p xs i h old old := by
  have space := sel.space
  have skipped : LaneEndCharge.debit p xs n pid (due s t p xs i) t = .ok () t :=
    LaneEndStages.skipPayment ((value h sel old).trans zero)
  refine ⟨?_,LaneEndPosted.untouched (setup h sel.frame (by omega) sel.align)
    (inputs h sel.frame) (extra h sel) (position h sel.lo sel.hi) (by omega) zero⟩
  rw [step h sel,MakerClock.bind skipped]

theorem charged (fr : GovernInput.Frame t u 96)
    (out : LaneEndCharge.Paid s u v p xs (record s p xs 3) cash (due s t p xs i).toNat paid) :
    ready s v p xs i h (ledger cash) paid := by
  obtain ⟨j,lo,hi,eq,eff⟩ := out.selected
  have level := fr.level
  have space := sel.space
  have align : u.stackSp.toNat%8 = 0 := by have := sel.align;omega
  have after := GovernInput.compose sel.frame fr
  have apart := separated h sel.hi hi sel.size (eq ▸ out.cashSize)
  exact LaneEndPosted.posted (setup h after (by omega) align) (inputs h after)
    ⟨image h after sel.hi,sel.size⟩ (position h sel.lo sel.hi) (by omega) eff out.level
    (position h lo hi) apart (value h sel (ledger cash)) out.charge out.withinLimit

end Program.LaneEndRowBank
