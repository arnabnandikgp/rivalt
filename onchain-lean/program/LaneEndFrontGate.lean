import LaneEndQuery

namespace Program.LaneEndFrontGate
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
open LaneEndPostSetup (Context execute query)
open LaneEndResponse (lift decideRows)
variable {v' : SvmState}

abbrev gate (p : Ptr) (xs : List SerializedAccSpec) (k : Bool) :=
  LaneEnd.eligible (ptr p xs 3) (ptr p xs 4) (ptr p xs 5) k

abbrev release (p : Ptr) (xs : List SerializedAccSpec) (n pid : Ptr) :=
  LaneEndPay.release (accPtr p xs 3) (accPtr p xs 5) n pid

theorem failed (bad : withdrawable (forecast s p xs LaneEndWitness.empty) k ≠ true)
    (err : Denied t op []) (choice : Option LaneEndWitness.Extra) :
    Response s t p xs op k choice := by
  cases choice with
  | none => exact err
  | some z =>
    have no : withdrawable (forecast s p xs z) k = false := Bool.eq_false_iff.mpr bad
    have reject := LaneEndRule.refused.mpr (Or.inl no)
    simp only [Response,reject,LaneEndResponse.attempted,no,Bool.false_eq_true,
      false_and,ite_false]
    exact err

theorem tooMany (large : ¬ n ≤ 64) :
    release p xs n pid t = .err 6011 t := by
  rw [release,LaneEndStages.parts,LaneEndStages.release,decide_eq_false large]
  rfl

theorem surplus (size : 6+n.toNat = xs.length) (large : ¬ n ≤ 64)
    (s : SvmState) (p : Ptr) (e : FirmRule.Env) (find : List Bytes → Option Key) :
    witnesses s p xs e find = none := by
  have high : 64 < n.toNat := by
    rw [UInt64.le_iff_toNat_le,show (64:Ptr).toNat = 64 by rfl] at large
    omega
  by_cases zero : read (record s p xs 5).data 149 8 = 0
  · have many := LaneEndResponse.size (s:=s) (p:=p) size
    have nonempty : (tail s p xs).isEmpty = false := by
      cases test : tail s p xs with
      | nil => rw [test,List.length_nil] at many;omega
      | cons => rfl
    rw [witnesses,← LaneEndSelect.comparison]
    simp [LaneEndSelect.select,zero,nonempty,guard]
  · rw [decideRows zero size]
    split
    · rfl
    · split
      · split
        · rw [ite_eq_right (by omega)]
        · split
          · rfl
          · rw [ite_eq_right (by omega)]
      · rfl

variable (h : Prefix s p len xs)
    (ctx : Context s t p len xs n pid used e find)
include h ctx

theorem gateStep (k : Bool) :
    gate p xs k t = .ok () t ∨ gate p xs k t = .err 6012 t := by
  have fact := LaneEndEligibility.step (budget:=record s p xs 1) (prior:=0) (seq:=0)
    (ledger:=LaneEndWitness.empty.ledger) (LaneEndPostSetup.image h ctx) k
  rw [gate,fact,OwnerProof.test]
  split <;> simp

theorem admission (k : Bool) :
    (gate p xs k t = .ok () t ∧
      (t.readU64 (ptr p xs 5+149) = 0 ∨ t.readU16 (ptr p xs 3+80) = 0)) ↔
      withdrawable (forecast s p xs LaneEndWitness.empty) k = true :=
  LaneEndEligibility.admission (budget:=record s p xs 1) (prior:=0) (seq:=0)
    (ledger:=LaneEndWitness.empty.ledger) (LaneEndPostSetup.image h ctx) k

theorem gateRefusal (bad : withdrawable (forecast s p xs LaneEndWitness.empty) k ≠ true) :
    Denied t (execute p xs n pid k) [] := by
  rcases gateStep h ctx k with ok|err
  · have no := mt (admission h ctx k).mp bad
    have nz : t.readU64 (ptr p xs 5+149) ≠ 0 := fun z => no ⟨ok,.inl z⟩
    have wrong : t.readU16 (ptr p xs 3+80) ≠ 0 := fun z => no ⟨ok,.inr z⟩
    have first : execute p xs n pid k t =
        (release p xs n pid >>= fun _ => LaneEndSteps.tail (ptr p xs 1)
          (accPtr p xs 3) (accPtr p xs 4) (accPtr p xs 5) k) t := by
      unfold gate ptr at ok
      rw [execute,LaneEndZero.execute,MakerClock.bind ok]
    by_cases small : n ≤ 64
    · have refused : release p xs n pid t = .err 6012 t := by
        unfold ptr at nz wrong
        rw [release,LaneEndStages.released small (LaneEndPostSetup.valid h ctx) rfl nz,ite_eq_right wrong]
      exact silent (first.trans (LaneEndCounter.fail refused _)) rfl
    · exact silent (first.trans (LaneEndCounter.fail (tooMany small) _)) rfl
  · unfold gate ptr at err
    refine silent (t:=t) (code:=6012) ?_ rfl
    rw [execute,LaneEndZero.execute,LaneEndCounter.fail err]

end Program.LaneEndFrontGate
