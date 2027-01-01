import LaneEndRowDecision

namespace Program.LaneEndResponse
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
open LaneEndWitness (Extra)
open LaneEndSelect (ownerOnly funded)
variable {z : Extra} {next : SolanaM Unit} {choice : Option Extra}

def forecast (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (z : Extra) :=
  initial (record s p xs 1) (record s p xs 3) (record s p xs 4) (record s p xs 5)
    z.prior z.sequence z.ledger

def attempted (ma pos : Raw) (x : State) (k : Bool) :=
  if withdrawable x k = true ∧ x.money.fraction ≠ 0 then pending ma pos x k else []

def name (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (i : Nat) :=
  (record s p xs i).account.key

def Response (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (op : SolanaM Unit)
    (k : Bool) : Option Extra → Prop
  | none => Denied t op []
  | some z =>
    let x := forecast s p xs z
    match settle x k with
    | none => Denied t op (attempted (record s p xs 3) (record s p xs 5) x k)
    | some y => ∃ w, ∃ a c : Option Nat, op t = .ok () w ∧ a.map (name s p xs) = z.residual ∧
        c.map (name s p xs) = z.cash ∧ Completed s w p xs a c x y

theorem lift (same : op t = next u) (quiet : traceOf u = traceOf t)
    (resp : Response s u p xs next k choice) : Response s t p xs op k choice := by
  cases choice with
  | none => exact transfer same quiet resp
  | some z =>
    simp only [Response] at resp ⊢
    cases ok : settle (forecast s p xs z) k with
    | none =>
      rw [ok] at resp
      exact transfer same quiet resp
    | some y =>
      rw [ok] at resp
      obtain ⟨w,a,c,run,out⟩ := resp
      exact ⟨w,a,c,same.trans run,out⟩

theorem selected {cash : Option Raw}
    (which : forecast s p xs z = x)
    (rowKey : some (name s p xs i) = z.residual)
    (cashKey : cash.map (fun a => a.account.key) = z.cash)
    (active : withdrawable x k = true)
    (nz : x.money.fraction ≠ 0)
    (resp : LaneEndRowDecision.Respond s t p xs op (some i) cash x n k) :
    Response s t p xs op k (if n.toNat = LaneEndAfterPay.width x then some z else none) := by
  unfold LaneEndRowDecision.Respond at resp
  split at resp
  · rename_i good
    simp only [ite_eq_left good,Response,which]
    cases ok : settle x k with
    | none =>
      rw [ok] at resp
      rw [attempted,ite_eq_left (And.intro active nz)]
      exact resp
    | some y =>
      rw [ok] at resp
      obtain ⟨w,c,run,eq,post⟩ := resp
      refine ⟨w,some i,c,run,rowKey,?_,post⟩
      rw [← cashKey,← eq,Option.map_map]
      rfl
  · rename_i bad
    rw [ite_eq_right bad]
    exact resp

theorem size (eq : 6+n.toNat = xs.length) : (tail s p xs).length = n.toNat := by
  rw [tail,List.length_drop,BankTable.count]
  omega

theorem eligible (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (k : Bool) (z : Extra) :
    withdrawable (forecast s p xs z) k = withdrawable (forecast s p xs LaneEndWitness.empty) k := rfl

abbrev witnesses (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec)
    (e : FirmRule.Env) (find : List Bytes → Option Key) :=
  LaneEndWitness.read e find (record s p xs 3) (record s p xs 5) (tail s p xs)

abbrev carry (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (r : Raw) :=
  LaneEndCredit.carry (read r.data 76 16) (read (record s p xs 5).data 149 8)

theorem decideRows (nz : read (record s p xs 5).data 149 8 ≠ 0) (eq : 6+n.toNat = xs.length)
    (e : FirmRule.Env) (find : List Bytes → Option Key) :
    witnesses s p xs e find =
      match LaneEndLookup.request e find (record s p xs 3) (tail s p xs) with
      | none => none
      | some r =>
        if read r.data 76 16 < LaneEndCredit.unit then
          if carry s p xs r = 0 then
            if n.toNat = 1 then some (ownerOnly r) else none
          else
            match request e find (record s p xs 3) (tail s p xs) with
            | none => none
            | some cash => if n.toNat = 3 then some (funded r cash) else none
        else none := by
  rw [witnesses,← LaneEndSelect.comparison]
  simp only [LaneEndSelect.select,ite_eq_right nz,size eq,Option.bind_eq_bind]
  cases LaneEndLookup.request e find (record s p xs 3) (tail s p xs) with
  | none => rfl
  | some r =>
    by_cases valid : read r.data 76 16 < LaneEndCredit.unit
    · by_cases zero : carry s p xs r = 0
      · unfold carry at zero
        by_cases one : n.toNat = 1 <;> simp [guard,valid,carry,zero,one]
      · unfold carry at zero
        cases request e find (record s p xs 3) (tail s p xs) <;>
          by_cases three : n.toNat = 3 <;> simp [guard,valid,carry,zero,three]
    · simp [guard,valid]

variable (h : Prefix s p len xs) (sel : Selected s t p xs i used)
    (ctx : LaneEndLedgerView.Context s t p len n (ptr p xs 3) pid xs used
      (record s p xs 3) e find)
    (found : LaneEndLookup.request e find (record s p xs 3) (tail s p xs) = some (record s p xs i))
    (active : withdrawable (forecast s p xs LaneEndWitness.empty) k = true)

include sel
theorem amountEq (old : Ledger) :
    credit (state s p xs i old).money = carry s p xs (record s p xs i) := by
  have nz : (state s p xs i old).money.fraction ≠ 0 := sel.nonzero
  rw [credit,ite_eq_right nz]
  rfl

include h ctx found active in
theorem response :
    Response s t p xs (rowOp s p xs i n pid k) k (witnesses s p xs e find) := by
  rw [decideRows sel.nonzero ctx.size,found]
  simp only [ite_eq_left sel.valid]
  by_cases zero : carry s p xs (record s p xs i) = 0
  · rw [ite_eq_left zero]
    have val := (amountEq sel LaneEndWitness.empty.ledger).trans zero
    have result := LaneEndRowDecision.noCredit h sel val active n pid
    have resp := selected (x:=state s p xs i LaneEndWitness.empty.ledger)
      (z:=ownerOnly (record s p xs i)) rfl rfl rfl active sel.nonzero result
    rw [LaneEndAfterPay.width,val,ite_eq_left rfl] at resp
    exact resp
  · rw [ite_eq_right zero]
    have pos : 0 < (due s t p xs i).toNat := by
      rw [value h sel LaneEndWitness.empty.ledger,amountEq sel]
      exact Nat.pos_of_ne_zero zero
    cases yes : request e find (record s p xs 3) (tail s p xs) with
    | none => exact LaneEndRowDecision.missing h sel ctx pos yes k
    | some cash =>
      have result := LaneEndRowDecision.requested h sel ctx pos yes active
      have resp := selected (x:=state s p xs i (ledger cash))
        (z:=funded (record s p xs i) cash) rfl rfl rfl active sel.nonzero result
      rw [LaneEndAfterPay.width,amountEq sel,ite_eq_right zero] at resp
      exact resp

end Program.LaneEndResponse
