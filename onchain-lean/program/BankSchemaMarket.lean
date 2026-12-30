import BankSchemaGate

namespace Program.BankSchemaMarket
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire GovernRoute
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n : Nat}

open Governance GovernInput
variable {e : Governance.Env} {g c d m u a : Raw} {ix : Bytes}
    {gov cfg dom pid mp sp rp code : Ptr}
open BankSchema

open BankSchemaGate

theorem unique {step : SvmStep Unit} {v : SvmState} {expected : Ptr}
    (actual : step = .err code v) (predicted : Error step expected) : code = expected := by
  obtain ⟨_,failed⟩ := predicted
  rw [actual] at failed
  exact (SvmStep.err.inj failed).1

def expected (c d m u : Raw) (eligible : Bool) : Ptr :=
  (prefixCode c d m u 6004).getD (if eligible then 6010 else 6007)

theorem first (wire : ValidSerializedInput s p xs len) (count : xs.length = 5)
    (failure : Error (start p xs len s) code) : Error (Govern.entry p s) code := by
  rw [marketEntry wire count]
  obtain ⟨v,err⟩ := failure
  refine ⟨v,?_⟩
  simp only [start,GovernRoute.five,Bind.bind,SolanaM.bind] at err ⊢
  cases h : root p xs len s with
  | err => rw [h] at err; exact err
  | ok _ z =>
    rw [h] at err
    simp only at err ⊢
    rw [err]

variable (link : GovernGate.Linked s p xs len e g c d m u ix)
    (base : Base e g c d) (pair : Pair e d m u)
    (count : xs.length = 5) (err : Govern.entry p s = .err code t)
include link base pair count err

theorem report {allowed : Bool}
    (receipt : GovernFive.Agrees s p xs e g c d m u ix allowed (Govern.entry p s)) :
    code = expected c d m u allowed := by
  have gate := BankSchemaGate.check link base pair
  rw [count,ite_eq_right (by decide : ¬(5:Nat) = 6)] at gate
  unfold expected
  cases result : prefixCode c d m u 6004 with
  | some n =>
    rw [result] at gate
    exact unique err (first link.serialized count gate)
  | none =>
    rw [result] at gate
    rw [err] at receipt
    exact (receipt.2.2 gate).2

end Program.BankSchemaMarket
