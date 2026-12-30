import LaneEndOutput

namespace Program.LaneEndRowDecision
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
open LaneEndRowBank (step value terms skip)
open LaneEndPosted (transfer)
open LaneEndLedgerView (request)
open LaneEndAfterPay (early denied done silent)
variable {op : SolanaM Unit}

def Respond (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (op : SolanaM Unit)
    (a : Option Nat) (cash : Option Raw) (x : State) (n : Ptr) (k : Bool) : Prop :=
  if n.toNat = LaneEndAfterPay.width x then
    match settle x k with
    | none => Denied t op (pending (record s p xs 3) (record s p xs 5) x k)
    | some y => ∃ w, ∃ c : Option Nat, op t = .ok () w ∧ c.map (record s p xs) = cash ∧ Completed s w p xs a c x y
  else Denied t op []

theorem unpaid (nz : x.money.fraction ≠ 0) (no : ¬ allows x)
    (fail : Denied t op []) : Respond s t p xs op a (some cash) x n k := by
  have rejected : settle x k = none := by
    cases ok : settle x k with
    | none => rfl
    | some y => exact (no (LaneEndAfterPay.needs nz ok).2).elim
  rw [Respond,rejected]
  split
  · have empty : pending (record s p xs 3) (record s p xs 5) x k = [] := by
      unfold pending
      split
      · rename_i h
        cases eq : pay x.money.ledger (credit x.money) with
        | none => rfl
        | some y => exact (no ⟨⟨y,eq⟩,h.2⟩).elim
      · rfl
    rw [empty]
    exact fail
  · exact fail

variable (h : Prefix s p len xs)
    (sel : Selected s t p xs i used)
include h sel

theorem finishStep (payment : ready s v p xs i h old paid)
    {cash : Option Raw}
    (same : rowOp s p xs i n pid k t = finish s t p xs i n k v)
    (quiet : traceOf v = traceOf t)
    (eligible : withdrawable (state s p xs i old) k = true)
    (complete : ∀ w y, settle (state s p xs i old) k = some y →
      LaneEndCarryTail.Output v w (ptr p xs 1) (ptr p xs i) (loc h)
        (record s p xs 1) (record s p xs 3) (record s p xs 4) (record s p xs 5) (record s p xs i)
        (state s p xs i old) y →
      ∃ c : Option Nat, c.map (record s p xs) = cash ∧
        Completed s w p xs (some i) c (state s p xs i old) y) :
    Respond s t p xs (rowOp s p xs i n pid k) (some i) cash (state s p xs i old) n k := by
  rw [Respond]
  split
  · rename_i len
    cases ok : settle (state s p xs i old) k with
    | none => exact transfer same quiet (denied payment (terms h sel old) sel.live eligible len ok)
    | some y =>
      obtain ⟨w,run,out⟩ := done payment (terms h sel old) sel.live len ok
      obtain ⟨c,eq,post⟩ := complete w y ok out
      exact ⟨w,c,same.trans run,eq,post⟩
  · rename_i bad
    exact transfer same quiet (early payment (terms h sel old) (fun a => bad a.2) k)

theorem noCredit (zero : credit (state s p xs i old).money = 0)
    (eligible : withdrawable (state s p xs i old) k = true) (n pid : Ptr) :
    Respond s t p xs (rowOp s p xs i n pid k) (some i) none (state s p xs i old) n k := by
  obtain ⟨same,start⟩ := skip h sel zero n pid k
  exact finishStep h sel start same rfl eligible
    (fun _ _ _ out => ⟨none,rfl,LaneEndOutput.skipped h sel out⟩)

theorem payment (fr : GovernInput.Frame t u 96)
    (op : LaneEndCharge.debit p xs n pid (due s t p xs i) t = .ok () v)
    (receipt : LaneEndCharge.Paid s u v p xs (record s p xs 3) cash (due s t p xs i).toNat paid)
    (eligible : withdrawable (state s p xs i (ledger cash)) k = true) :
    Respond s t p xs (rowOp s p xs i n pid k) (some i) (some cash) (state s p xs i (ledger cash)) n k := by
  obtain ⟨_,_,_,_,eff⟩ := receipt.selected
  refine finishStep h sel (LaneEndRowBank.charged h sel fr receipt) ?_ (eff.quiet.trans fr.trace)
    eligible ?_
  · rw [step h sel,MakerClock.bind op]
  · intro w y ok out
    obtain ⟨j,eq,post⟩ := LaneEndOutput.posted h sel fr receipt ok out
    exact ⟨some j,congrArg some eq,post⟩

theorem stopped (fail : LaneEndCharge.Refusal t p xs n pid (due s t p xs i)) (k : Bool) :
    Denied t (rowOp s p xs i n pid k) [] := by
  obtain ⟨c,v,err,tr,_⟩ := fail
  apply silent (t:=v) (code:=c) _ tr
  rw [step h sel,LaneEndCounter.fail err]

variable (ctx : LaneEndLedgerView.Context s t p len n (ptr p xs 3) pid xs used
    (record s p xs 3) e find)
    (positive : 0 < (due s t p xs i).toNat)

include ctx positive

theorem missing (no : request e find (record s p xs 3) (tail s p xs) = none) (k : Bool) :
    Denied t (rowOp s p xs i n pid k) [] :=
  stopped h sel (LaneEndCharge.missing ctx positive no) k

theorem requested (yes : request e find (record s p xs 3) (tail s p xs) = some cash)
    (eligible : withdrawable (state s p xs i (ledger cash)) k = true) :
    Respond s t p xs (rowOp s p xs i n pid k) (some i) (some cash) (state s p xs i (ledger cash)) n k := by
  have eq := value h sel (ledger cash)
  by_cases perm : LaneEndPayment.permitted (record s p xs 3) cash (due s t p xs i).toNat
  · obtain ⟨⟨a,paid⟩,cap⟩ := perm
    obtain ⟨u,v,fr,op,out⟩ := LaneEndCharge.accepted h ctx positive yes paid cap
    exact payment h sel fr op out eligible
  · obtain ⟨c,v,err,_,tr,back⟩ := LaneEndCharge.refused h ctx positive yes perm
    refine unpaid sel.nonzero ?_ (stopped h sel ⟨c,v,err,tr,back⟩ k)
    intro possible
    apply perm
    rw [LaneEndPayment.permitted,eq]
    exact ⟨possible.1,possible.2.resolve_left (Nat.ne_of_gt (eq ▸ positive))⟩

end Program.LaneEndRowDecision
