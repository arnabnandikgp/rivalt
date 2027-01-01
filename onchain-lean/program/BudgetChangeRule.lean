import BudgetChange
import BudgetOpenStart
import ActivateLaneKey

namespace Program.BudgetChangeRule
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime distinct)
variable {s t u v w : SvmState} {p len pid ix count : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg data : Bytes} {g c m b : Row} {rows rest out : List Row}

def selector : Bytes := [235,238,183,201,147,159,32,235]
abbrev selected (msg : Bytes) := 8 ≤ msg.length ∧ msg.take 8 = selector

abbrev header (rt : Runtime) (g c m b : Row) :=
  g.raw.signer = true ∧
  BudgetOpenRule.record rt c 42 [45,39,101,43,115,72,131,40] ∧
  BudgetOpenRule.record rt m 83 [219,190,213,55,0,227,198,154] ∧
  BudgetOpenRule.record rt b 76 [40,78,157,206,244,6,41,70] ∧
  b.raw.account.writable = true

abbrev seeds (m b : Row) : List Bytes :=
  [Creation.seed "exposure_cap",Governance.field m.raw 42 4,[0,0],[byte b.raw 9]]

abbrev authorized (rt : Runtime) (g c m b : Row) :=
  ((rt.env.derive (BudgetOpenRule.config c.raw) = some c.raw.account.key ∧
    BudgetOpenRule.tied c g) ∧
   (rt.env.derive (BudgetOpenRule.market m.raw) = some m.raw.account.key ∧ byte m.raw 8 = 7)) ∧
  (rt.env.derive (seeds m b) = some b.raw.account.key ∧ BudgetOpenRule.tied b m)

abbrev revision (data : Bytes) := Wire.read data 52 8
abbrev assigned (data : Bytes) := Wire.read data 60 8
abbrev sequence (data : Bytes) := Wire.read data 68 8
abbrev expected (msg : Bytes) := Wire.read msg 8 8
abbrev limit (msg : Bytes) := Wire.read msg 16 8
abbrev stress (msg : Bytes) := Wire.read msg 24 2

/-- Configuration may close all unused capacity, including a zero limit.
The current assignment is the floor, even on a decrease. -/
abbrev capacity (data msg : Bytes) :=
  revision data = expected msg ∧ assigned data ≤ limit msg ∧ stress msg ≤ 10000

abbrev advances (data : Bytes) := revision data + 1 < 2^64 ∧ sequence data + 1 < 2^64
abbrev valid (data msg : Bytes) := capacity data msg ∧ advances data

def updated (data msg : Bytes) :=
  let a := Wire.put data 42 (encode 8 (limit msg))
  let b := Wire.put a 50 (encode 2 (stress msg))
  let c := Wire.put b 52 (encode 8 (revision data + 1))
  Wire.put c 68 (encode 8 (sequence data + 1))

def result (g c m b : Row) (msg : Bytes) :=
  [g,c,m,{b with raw := {b.raw with data := updated b.raw.data msg}}]

abbrev accept (rt : Runtime) (msg : Bytes) (g c m b : Row) :=
  selected msg ∧ distinct g c m b ∧ header rt g c m b ∧ authorized rt g c m b ∧
    26 ≤ msg.length ∧ valid b.raw.data msg

def commit (rt : Runtime) (msg : Bytes) (rows : List Row) : Option (List Row) := do
  let [g,c,m,b] := rows | none
  guard (accept rt msg g c m b)
  return result g c m b msg

theorem requested : commit rt msg [g,c,m,b] = some out ↔
    accept rt msg g c m b ∧ result g c m b msg = out := by
  simp only [commit,Bind.bind,Option.bind_eq_some_iff,guard]
  by_cases yes : accept rt msg g c m b
  · rw [ite_eq_left yes,and_iff_right yes]
    simp
  · rw [ite_eq_right yes,iff_false_intro (not_and_of_not_left _ yes)]
    simp

theorem shape (ok : commit rt msg rows = some out) :
    ∃ g c m b, rows = [g,c,m,b] ∧ accept rt msg g c m b ∧ result g c m b msg = out := by
  match rows with
  | [g,c,m,b] => exact ⟨g,c,m,b,rfl,requested.mp ok⟩
  | [] | [_] | [_,_] | [_,_,_] | _::_::_::_::_::_ => simp [commit] at ok

end Program.BudgetChangeRule
