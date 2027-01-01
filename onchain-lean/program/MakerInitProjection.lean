import MakerInitBinding

namespace Program.MakerInitProjection
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerInitRule GovernInput
variable {s t u w : SvmState} {owner book price ix buf : Ptr} {rt : MakerInitRule.Runtime}
    {who b a : Raw} {msg : Bytes} {bb pb : UInt8}

open BankSetupSearch (base Scratch)
open CreateSingle (Opened Mapping Permitted)
open CreateBank (Allocated cost funds)
variable {pid sys dst count space : Ptr} {system : Raw} {seeds : List Bytes}
    {e : Governance.Env} {args post v : SvmState} {bump : UInt8}

open BankTable (descriptor Table)
open BankWire (message)
open MakerWire (row)
variable {p len : Ptr} {xs : List SerializedAccSpec} {keys : Nat → Key}

open MakerInitRoute (actor dstB dstP program first second finish Selected)
open MakerInitFunds (runtime)
open BankSetupMap (Service Call)
open MakerDynamic (name data)
open MakerInitBank (ixPtr pidPtr one two bill accounts cash)
open MakerInitPlan (submitted total)
open MakerInitPlace (Layout coin own op Outside)
variable (h : MakerInitBank.Context s p xs len e keys) (four : xs.length = 4)
    (sel : Selected s p xs len)
    (left : one s t p xs len bb) (right : two t u p xs len pb)

open MakerInitDecision (Effect request Allows)
variable (out : Effect s u post p xs len bb pb)

def prior (xs : List SerializedAccSpec) := (List.range xs.length).map (BankSetupLedger.cash xs)

def prediction (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Governance.Env) :=
  MakerInitRule.create (runtime s e) (message s p xs len) (BankTable.records s p xs) (prior xs)

def remainder (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (e : Governance.Env) :=
  MakerInitPlan.remainderOK (runtime s e) (cash s p xs)

def change (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  ([(row s p xs 0).data,(BankRegWrite.image s post p xs 1 619).data,
    (BankRegWrite.image s post p xs 2 82).data,(row s p xs 3).data],
    MakerInitRead.balances post p xs,[configured (row s p xs 0) (row s p xs 1) (message s p xs len)])

theorem other {original : List Raw} {balances : List Nat} (bad : original.length ≠ 4) :
    MakerInitRule.create rt msg original balances = none := by
  match original with
  | [] | [_] | [_,_] | [_,_,_] | _::_::_::_::_::_ => rfl
  | [_,_,_,_] => exact False.elim (bad rfl)

include h four in
theorem source : BankTable.records s p xs = accounts s p xs ∧ prior xs = bill s p xs := by
  have tab := MakerInitBank.table h
  have balance (i : Nat) (lt : i < xs.length) :
      funds s (accPtr p xs i) = BankSetupLedger.cash xs i :=
    congrArg UInt64.toNat (BankTable.slot tab lt).balance
  have init := h.unpaid four
  constructor
  · rw [BankTable.records,four];rfl
  · rw [prior,four,bill,cash,actor,program,balance 0 (by omega),balance 3 (by omega)]
    change [_,(descriptor xs 1).lamports.toNat,(descriptor xs 2).lamports.toNat,_] = _
    rw [init.1,init.2]
    rfl

include h in
theorem finalization :
    prediction s p xs len e =
      if xs.length = 4 ∧ remainder s p xs e = true then
        (request s p xs len e).map (fun bp =>
          MakerInitPlan.receipt (runtime s e) (message s p xs len) (row s p xs 0) (row s p xs 1)
            (row s p xs 3) (cash s p xs) (funds s (program p xs)) bp.1 bp.2)
      else none := by
  by_cases n : xs.length = 4
  · obtain ⟨rows,funds⟩ := source h n
    rw [prediction,rows,funds,accounts,bill,MakerInitPlan.finalization]
    simp only [n,true_and]
    rfl
  · rw [prediction,other (by rw [BankTable.count];exact n),ite_eq_right (fun good => n good.1)]

include h in
theorem denied (bad : ¬Allows s p xs len e) : prediction s p xs len e = none := by
  rw [finalization h]
  split
  · next n =>
    cases req : request s p xs len e with
    | none => rfl
    | some x => exact False.elim (bad ⟨n.1,x,req⟩)
  · rfl

include h four in
theorem project (yes : request s p xs len e = some (bb,pb))
    (images : MakerInitRead.Images s post p xs len e bb pb) :
    prediction s p xs len e = if remainder s p xs e then some (change s post p xs len) else none := by
  rw [finalization h,yes]
  simp only [four,true_and,Option.map_some,change,images.bookImage,images.priceImage,images.ledger,
    CreateListHost.initialized,MakerInitPlan.receipt]

end Program.MakerInitProjection
