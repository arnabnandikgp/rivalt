import OrderClose
import MakerRoute
import CollectSequence

namespace Program.OrderRule
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
/-- The address service is for the receiver program and includes the stored bump. -/
structure Env where
  program : Key
  derive : List Bytes → Option Key
  height : UInt64

structure Row where
  raw : Raw
  funds : UInt64

def selector : Bytes := [202,149,190,201,45,231,157,8]

def seeds (page : Raw) : List Bytes :=
  [[111,114,100,101,114,115,95,118,49],Governance.field page 10 32,
    Governance.field page 42 32,[byte page 106],[byte page 9]]

def Active (page : Raw) : Nat := read page.data 107 2

abbrev Selected (msg : Bytes) := 8 ≤ msg.length ∧ msg.take 8 = selector

abbrev Header (e : Env) (a b : Row) :=
  a.raw.signer = true ∧ a.raw.account.writable = true ∧ b.raw.account.writable = true ∧
  b.raw.account.program = e.program ∧ 109 ≤ b.raw.data.length ∧
  b.raw.data.take 8 = [110,16,26,69,189,219,27,203]

abbrev Authorized (e : Env) (a b : Row) :=
  byte b.raw 8 = 1 ∧ key b.raw 74 = a.raw.account.key ∧
  e.height = 1 ∧ Active b.raw = 0

abbrev Enough (a b : Row) := a.funds.toNat + b.funds.toNat < 2^64

abbrev Ready (e : Env) (a b : Row) :=
  a.raw.account.key ≠ b.raw.account.key ∧ Header e a b ∧
    e.derive (seeds b.raw) = some b.raw.account.key ∧ Authorized e a b ∧ Enough a b

/-- Model the visible account projection after runtime reaping of the closed page. -/
def output (a b : Row) : List Row :=
  [{a with funds := a.funds + b.funds},
   ⟨⟨{b.raw.account with program := 0},b.raw.signer,false,[]⟩,0⟩]

def close (e : Env) (msg : Bytes) (rows : List Row) : Option (List Row) :=
  match rows with
  | [a,b] => if Selected msg ∧ Ready e a b then some (output a b) else none
  | _ => none

theorem commit (e : Env) (msg : Bytes) (rows result : List Row) :
    close e msg rows = some result ↔
      ∃ a b, rows = [a,b] ∧ Selected msg ∧ Ready e a b ∧ result = output a b := by
  match rows with
  | [] | [_] | _::_::_::_ => simp [close]
  | [a,b] =>
    constructor
    · intro op
      rw [close] at op
      split at op
      · rename_i h
        exact ⟨a,b,rfl,h.1,h.2,(Option.some.inj op).symm⟩
      · contradiction
    · rintro ⟨c,d,eq,sel,ready,rfl⟩
      cases eq
      rw [close,ite_eq_left ⟨sel,ready⟩]

theorem sum {a b : Row} (fit : Enough a b) :
    (a.funds+b.funds).toNat = a.funds.toNat + b.funds.toNat :=
  u64_add_toNat_noWrap fit

end Program.OrderRule
