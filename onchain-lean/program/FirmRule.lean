import FirmChange
import MakerExitComplete

namespace Program.FirmRule
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
variable {s t u post : SvmState} {p o a b pid ix clk len count : Ptr}
    {actor book out : Raw} {msg : Bytes} {move : Bool}
    {xs : List SerializedAccSpec} {keys : Nat → Key}

structure Env where
  clearing : Key
  address : List Bytes → Option Key
  slot : UInt64
  time : UInt64

variable {e : Env}

def selector (move : Bool) : Bytes :=
  if move then [41,22,153,226,11,221,157,15] else [234,154,217,28,21,128,167,107]

def width (move : Bool) : Nat := if move then 24 else 16

def tag : Bytes := [252,107,211,240,50,85,43,104]
def seeds (book : Raw) : List Bytes := [[102,105,114,109],(book.data.drop 10).take 32,[byte book 9]]

def authorized (e : Env) (actor book : Raw) : Bool :=
  actor.signer && book.account.writable && book.account.program == e.clearing &&
    book.data.length == 1750 && book.data.take 8 == tag &&
    e.address (seeds book) == some book.account.key && byte book 8 == 7

def value (msg : Bytes) (i : Nat) := UInt64.ofNat (Wire.read msg i 8)

def current (e : Env) (actor book : Raw) (msg : Bytes) (move : Bool) : Bool :=
  let owner := actor.account.key == key book 42
  byte book 186 == 1 && word book 114 == value msg 8 &&
    (if move then
      (owner || actor.account.key == key book 74) && e.slot < word book 170 &&
      e.time.toBitVec.toInt < (word book 178).toBitVec.toInt &&
      word book 138 ≤ value msg 16 && value msg 16 ≤ word book 146
    else owner)

def room (book : Raw) (move : Bool) : Bool :=
  (word book 114).toNat + 1 < 2^64 && (move || (word book 106).toNat + 1 < 2^64)

def changed (e : Env) (book : Raw) (msg : Bytes) (move : Bool) : Raw :=
  let n := word book 114 + 1
  let next := if move then
    write64 (write64 (write64 (write64 book.data 114 n) 130 (value msg 16))
      154 e.slot) 162 e.time
  else put (write64 (write64 book.data 106 (word book 106+1)) 114 n) 186 [0]
  {book with data := next}

def execute (e : Env) (msg : Bytes) (accounts : List Raw) (move : Bool) : Option (List Raw) := do
  let [actor,book] := accounts | none
  guard (msg.take 8 == selector move && width move ≤ msg.length && authorized e actor book &&
    current e actor book msg move && room book move)
  return [actor,changed e book msg move]

theorem decision :
    execute e msg [actor,book] move = some [actor,out] ↔
      msg.take 8 = selector move ∧ width move ≤ msg.length ∧ authorized e actor book = true ∧
      current e actor book msg move = true ∧ room book move = true ∧ out = changed e book msg move := by
  simp [execute,guard,Option.bind_eq_some_iff,and_assoc]
  <;> grind

theorem size (ok : authorized e actor book) : book.data.length = 1750 := by
  simp only [authorized,Bool.and_eq_true,beq_iff_eq] at ok
  exact ok.1.1.1.2

theorem counter (x : Ptr) : (x != 0xffffffffffffffff) = true ↔ x.toNat+1 < 2^64 := by
  rw [MakerExitWrite.increment,UInt64.lt_iff_toNat_lt,
    show Custody.largest.toNat = 18446744073709551615 by rfl]
  omega

end Program.FirmRule
