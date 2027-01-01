import BackstopExit
import StartRights

namespace Program.BackstopExitRule
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open AccountView (keyPtr dataPtr)
variable {s t u v w : SvmState} {p len pid ix tag size : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row}
open Governance (asBytes field)
open MakerInitRule (part)

structure Fixed where
  owner : Row
  margin : Row
  capacity : Row

def Fixed.list (f : Fixed) (tail : List Row := []) :=
  f.owner::f.margin::f.capacity::tail

def selector : Bytes := [73,213,118,154,78,252,161,22]
abbrev selected (msg : Bytes) := 8 ≤ msg.length ∧ msg.take 8 = selector

def distinct (f : Fixed) := (List.range 3).all fun i =>
  (List.range i).all fun j => OrderInput.name (f.list []) j != OrderInput.name (f.list []) i

abbrev record (rt : Runtime) (a : Row) (width : Nat) (disc : Bytes) :=
  a.raw.account.program = rt.env.program ∧ width ≤ a.raw.data.length ∧ a.raw.data.take 8 = disc

abbrev header (rt : Runtime) (f : Fixed) :=
  f.owner.raw.signer = true ∧
  record rt f.margin 162 [152,17,142,195,80,196,161,48] ∧
  162 + 96 * Wire.read f.margin.raw.data 150 4 ≤ f.margin.raw.data.length ∧
  record rt f.capacity 127 [205,245,246,16,39,28,222,18] ∧ f.capacity.raw.account.writable = true

def seeds (tag : Bytes) (parent : Key) (a : Raw) : List Bytes :=
  [tag,asBytes parent,field a 74 4,[byte a 9]]

def root : Bytes := [109,97,114,103,105,110]
def cap : Bytes := [98,97,99,107,115,116,111,112,95,99,97,112]

abbrev margin (o m : Raw) :=
  key m 42 = o.account.key ∧ byte m 8 = 7 ∧ byte m 79 = 2 ∧ byte m 78 = 0 ∧ byte m 82 = 0

abbrev active (m c : Raw) :=
  key c 10 = m.account.key ∧ byte c 8 = 7 ∧ byte c 118 = 1

abbrev authentic (rt : Runtime) (f : Fixed) :=
  rt.env.derive (seeds root f.owner.raw.account.key f.margin.raw) = some f.margin.raw.account.key ∧
  margin f.owner.raw f.margin.raw ∧
  rt.env.derive (seeds cap f.margin.raw.account.key f.capacity.raw) = some f.capacity.raw.account.key ∧
  active f.margin.raw f.capacity.raw

abbrev delay (c : Raw) : Int := (word c 102).toBitVec.toInt
abbrev deadline (now : Int) (c : Raw) := now + delay c
abbrev allowed (now : Int) (c : Raw) :=
  word c 110 = 0 ∧ 0 ≤ now ∧ 0 < delay c ∧ deadline now c < 2^63 ∧
  (word c 119).toNat + 1 < 2^64

def updated (now : Int) (c : Raw) : Bytes :=
  c.data.take 110 ++ encode 8 (deadline now c).toNat ++ [1] ++
    encode 8 ((word c 119).toNat + 1) ++ c.data.drop 127

def event (m d k : Bytes) : Bytes :=
  encode 8 0xc807ccc5e2bb402d ++ [7] ++ part m 10 32 ++ part d 74 4 ++ k ++
    part d 10 64 ++ part m 42 32 ++ part d 119 8 ++ part d 118 1 ++ part d 78 40

def payload (rt : Runtime) (f : Fixed) : Bytes :=
  event f.margin.raw.data (updated rt.now f.capacity.raw) (asBytes f.capacity.raw.account.key)

def result (rt : Runtime) (f : Fixed) : List Row :=
  [f.owner,f.margin,{f.capacity with raw := {f.capacity.raw with data := updated rt.now f.capacity.raw}}]

abbrev approved (rt : Runtime) (msg : Bytes) (f : Fixed) :=
  selected msg ∧ distinct f = true ∧ header rt f ∧ authentic rt f ∧ allowed rt.now f.capacity.raw

def attempt (rt : Runtime) (msg : Bytes) (rows : List Row) : Option (List Row × Bytes) := do
  let [o,m,c] := rows | none
  let f : Fixed := ⟨o,m,c⟩
  guard (approved rt msg f)
  return (result rt f,payload rt f)

variable {f : Fixed} {ev : Bytes}

theorem requested : attempt rt msg (f.list []) = some (out,ev) ↔
    approved rt msg f ∧ out = result rt f ∧ ev = payload rt f := by
  cases f
  simp only [attempt,Fixed.list,Bind.bind,Option.bind_eq_some_iff,guard]
  split
  · rename_i ok
    rw [and_iff_right ok]
    simp [eq_comm]
  · rename_i no
    simp only [no,false_and,reduceCtorEq,exists_const]

theorem shape (op : attempt rt msg rows = some (out,ev)) :
    ∃ f, rows = Fixed.list f [] ∧ approved rt msg f ∧ out = result rt f ∧ ev = payload rt f := by
  match rows with
  | [] | [_] | [_,_] | _::_::_::_::_ => simp [attempt] at op
  | [o,m,c] => exact ⟨⟨o,m,c⟩,rfl,(requested (f:=⟨o,m,c⟩)).mp op⟩

end Program.BackstopExitRule
