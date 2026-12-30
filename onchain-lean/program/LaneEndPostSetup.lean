import LaneEndResponse

namespace Program.LaneEndPostSetup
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
variable {x : State} {a c : Option Nat}
open LaneEndOutput (Completed)
open LaneEndResponse (Response witnesses forecast)
open LaneEndAfterPay (silent)
open LaneEndRowBank (fraction)
variable {op : SolanaM Unit} {z : LaneEndWitness.Extra}

structure Context (s t : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (n pid : Ptr) (used : Nat) (e : FirmRule.Env) (find : List Bytes → Option Key) : Prop where
  frame : GovernInput.Frame s t used
  size : 6+n.toNat = xs.length
  program : Address.Stored t pid e.clearing
  space : 904 < t.stackSp.toNat
  aligned : t.stackSp.toNat%8 = 0
  slots : read (record s p xs 3).data 150 4 ≤ 16
  enabled : (byte (record s p xs 4) 190).toNat = 1 ∨ (byte (record s p xs 4) 190).toNat = 2
  live : byte (record s p xs 5) 44 = 0
  ownerService : LaneEndFind.answer (t.stackSp-128+88) (LaneEndFind.search t (ptr p xs 3) pid) =
    find (LaneEndWitness.residualSeeds (record s p xs 3))
  cashService : ∀ u, GovernInput.Frame t u 128 → ∀ j, 5 < j → j < xs.length →
    LaneEndLedgerView.cfg e (record s p xs 3) (tail s p xs) = some (record s p xs j) →
      LaneEndDomain.Service u (ptr p xs j) pid (record s p xs j) find

abbrev execute (p : Ptr) (xs : List SerializedAccSpec) (n pid : Ptr) (k : Bool) :=
  LaneEndZero.execute (ptr p xs 1) (accPtr p xs 3) (accPtr p xs 4) (accPtr p xs 5) n pid k

abbrev query (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (n pid : Ptr) (k : Bool) :
    SolanaM Unit := do
  let r ← LaneEndLookup.run p xs n (ptr p xs 3) pid
  let a ← inputAddr r 100
  LaneEndStages.rowStep (accPtr p xs 3) (accPtr p xs 5) a (fraction s p xs) n pid
  LaneEndSteps.tail (ptr p xs 1) (accPtr p xs 3) (accPtr p xs 4) (accPtr p xs 5) k

variable (h : Prefix s p len xs)
    (ctx : Context s t p len xs n pid used e find)
include h ctx

theorem image :
    LaneEndEligibility.Image t (ptr p xs 3) (ptr p xs 4) (ptr p xs 5)
      (record s p xs 3) (record s p xs 4) (record s p xs 5) := by
  have before := inputs h ctx.frame
  exact ⟨before.margin.image,h.ms,ctx.slots,before.book.image,h.ls,before.position.image,h.ps,
    ctx.enabled,ctx.live⟩

theorem owner :
    LaneEndLookup.Context s t p len n (ptr p xs 3) pid xs used (record s p xs 3) e find := by
  have many := h.many
  have low := Nat.le_trans h.input.low (BankTable.slot (table h) (i:=3) (by omega)).high
  have depth := ctx.frame.level
  have space := ctx.space
  refine ⟨h.input,ctx.frame,h.fresh,ctx.size,h.ms,(image h ctx).margin,?_,ctx.program,by omega,ctx.ownerService⟩
  exact Nat.le_trans (show t.stackSp.toNat ≤ s.stackSp.toNat by omega) low

theorem ledgerContext (fr : GovernInput.Frame t u 128) :
    LaneEndLedgerView.Context s u p len n (ptr p xs 3) pid xs (used+128) (record s p xs 3) e find := by
  have depth := fr.level
  have space := ctx.space
  have above := (owner h ctx).above
  have many := h.many
  have start := GovernInput.compose ctx.frame fr
  exact ⟨h.input,start,h.fresh,ctx.size,h.ms,LaneEndBankRows.image h start (by omega),by omega,
    GovernInput.keyAfter ctx.program fr,by omega,ctx.cashService u fr⟩

theorem valid : LaneEndResidual.validate (accPtr p xs 5) n 0 t = .ok () t :=
  LaneEndCursor.valid h.input ctx.frame h.fresh (Nat.le_of_eq ctx.size) rfl

theorem amount : t.readU64 (ptr p xs 5+149) = fraction s p xs := by
  have size := h.ps
  exact OwnerRead.wordAt (image h ctx).position 149 (by omega)

end Program.LaneEndPostSetup
