import LaneEndCompare

namespace Program.LaneEndOutcome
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
open LaneEndResponse (name)
open BankTable (records)
variable {keys : Nat → Key} {ix : Bytes}
open LaneEndWitness (Extra)
open LaneEndHost (prepare outputs Request)
open LaneEndBankRead (Writes)
variable {req : Request} {op : SolanaM Unit} {post : SvmState}
open LaneEndCompare (allowed request)
open LaneEndPostSetup (Context execute)

structure Committed (s post : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (e : FirmRule.Env) (find : List Bytes → Option Key) (ix : Bytes) : Prop where
  recordsMatch : ∃ logs, LaneEndHost.run e find ix (records s p xs) = some (records post p xs,logs) ∧
    traceOf post = traceOf (OwnerTriple.logged s logs)
  cash : MakerReadback.Balances s post p xs
  frame : ∃ a c, BankRetain.Preserved s post p xs len (Writes a c) ∧
    (∀ i, a = some i → 5 < i ∧ i < xs.length ∧ (record s p xs i).data.length = 100) ∧
    (∀ j, c = some j → 5 < j ∧ j < xs.length ∧ (record s p xs j).data.length = 76)
  financial : ∃ req y, prepare e find ix (records s p xs) = some req ∧
    settle (LaneEndHost.state req) req.keep = some y ∧ outputs req y = records post p xs ∧
    LaneEndReceipt.Effect req y

def Receipt (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (e : FirmRule.Env) (find : List Bytes → Option Key) (ix : Bytes) : SvmStep Unit → Prop
  | .ok _ post => Committed s post p len xs e find ix
  | .err c post => LaneEndHost.run e find ix (records s p xs) = none ∧
    traceOf post = traceOf (OwnerTriple.logged s (LaneEndHost.attempted e find ix (records s p xs))) ∧
    OwnerReceipt.visible s (.err c post) = s

theorem refusal (none : LaneEndHost.run e find ix (records s p xs) = none)
    (denied : Denied t op logs) (quiet : traceOf t = traceOf s)
    (agree : LaneEndHost.attempted e find ix (records s p xs) = logs) :
    Receipt s p len xs e find ix (op t) := by
  obtain ⟨c,u,err,tr,_⟩ := denied
  rw [err,Receipt,agree]
  exact ⟨none,tr.trans (LaneEndTail.logs quiet),rfl⟩

variable (h : Prefix s p len xs) (canonical : BankAlias.Canonical xs keys)
    (tag : ix.take 8 = selector k)
    (access : allowed s p xs e = true)
    (slot : e.slot = s.slot)

include h canonical slot in
theorem success (choice : witnesses s p xs e find = some z)
    (req : prepare e find ix (records s p xs) = some (request s p xs k z))
    (ok : settle (forecast s p xs z) k = some y)
    (r : a.map (name s p xs) = z.residual) (l : c.map (name s p xs) = z.cash)
    (out : Completed s post p xs a c (forecast s p xs z) y) :
    Committed s post p len xs e find ix := by
  have same := LaneEndCompare.readback h canonical choice ok r l out
  obtain ⟨frame,cash⟩ := LaneEndBankRead.preserve h out
  have settled : settle (LaneEndHost.state (request s p xs k z)) (request s p xs k z).keep = some y := ok
  refine ⟨⟨_,LaneEndHost.accepted.mpr ⟨_,_,req,settled,same,rfl⟩,?_⟩,cash,
    ⟨a,c,frame,?_,?_⟩,_,_,req,settled,same,LaneEndReceipt.closed req settled⟩
  · rw [slot]
    exact out.trace
  · intro i eq
    obtain ⟨lo,hi,sz,_⟩ := out.residual i eq
    exact ⟨lo,hi,sz⟩
  · intro i eq
    obtain ⟨lo,hi,sz,_⟩ := out.balances i eq
    exact ⟨lo,hi,sz⟩

theorem decline (prepared : prepare e find ix (records s p xs) = some req)
    (no : settle (LaneEndHost.state req) req.keep = none)
    (quiet : traceOf t = traceOf s)
    (denied : Denied t op (LaneEndResponse.attempted req.margin req.pos (LaneEndHost.state req) req.keep)) :
    Receipt s p len xs e find ix (op t) := by
  have rejected : LaneEndHost.run e find ix (records s p xs) = none := by
    simp only [LaneEndHost.run,prepared,Option.bind_eq_bind,Option.bind_some,no,Option.bind_none]
  exact refusal rejected denied quiet (LaneEndCompare.attempts prepared no)

include h canonical slot tag access in
theorem complete (quiet : traceOf t = traceOf s)
    (answer : Response s t p xs op k (witnesses s p xs e find)) :
    Receipt s p len xs e find ix (op t) := by
  have prepared := LaneEndCompare.prepared h canonical tag access find
  cases choice : witnesses s p xs e find with
  | none =>
    rw [choice,Option.map_none] at prepared
    rw [choice,Response] at answer
    exact refusal (by rw [LaneEndHost.run,prepared];rfl) answer quiet
      (by rw [LaneEndHost.attempted,prepared];rfl)
  | some z =>
    rw [choice,Option.map_some] at prepared
    simp only [choice,Response] at answer
    cases plan : settle (forecast s p xs z) k with
    | none =>
      rw [plan] at answer
      have no : settle (LaneEndHost.state (request s p xs k z)) (request s p xs k z).keep = none := plan
      exact decline prepared no quiet answer
    | some y =>
      rw [plan] at answer
      obtain ⟨w,a,c,ok,r,l,out⟩ := answer
      rw [ok,Receipt]
      exact success h canonical slot choice prepared plan r l out

include h canonical slot tag access in
theorem executeReceipt (ctx : Context s t p len xs n pid used e find) :
    Receipt s p len xs e find ix (execute p xs n pid k t) :=
  complete h canonical tag access slot ctx.frame.trace (LaneEndExecute.complete h ctx k)

variable {step : SvmStep Unit} (receipt : Receipt s p len xs e find ix step)
include receipt

theorem accepted :
    (∃ rows logs, LaneEndHost.run e find ix (records s p xs) = some (rows,logs)) ↔
      ∃ post, step = .ok () post ∧ Committed s post p len xs e find ix := by
  cases step with
  | err c u =>
    rw [Receipt] at receipt
    simp [receipt.1]
  | ok a u =>
    cases a
    rw [Receipt] at receipt
    obtain ⟨logs,ok,_⟩ := receipt.recordsMatch
    exact ⟨fun _ => ⟨u,rfl,receipt⟩,fun _ => ⟨_,logs,ok⟩⟩

theorem refused :
    LaneEndHost.run e find ix (records s p xs) = none ↔
      ∃ c post, step = .err c post ∧ traceOf post =
        traceOf (OwnerTriple.logged s (LaneEndHost.attempted e find ix (records s p xs))) ∧
        OwnerReceipt.visible s step = s := by
  cases step with
  | err c u =>
    rw [Receipt] at receipt
    exact ⟨fun _ => ⟨c,u,rfl,receipt.2⟩,fun _ => receipt.1⟩
  | ok a u =>
    rw [Receipt] at receipt
    obtain ⟨_,ok,_⟩ := receipt.recordsMatch
    simp [ok]

end Program.LaneEndOutcome
