import BankRegReceipt
import BankSingleRent

namespace Program.BankRegAllocation
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankRegWire BankRegExtra BankRegTerms BankRegRule BankSetupLedger BankSingleRent
open BankAuthority CreateBank
variable {xs : List SerializedAccSpec} {op : Op} {e : Env} {hash : Registry.Digest}

def space : Op → Ptr
  | .root | .child => 34
  | .page => 4393
  | .cross | .position => 124
  | .residual => 100

def entry (op : Op) : Engine.Entry :=
  let name := match op with
    | .root => "prepare_directory_root"
    | .child => "prepare_directory_child"
    | .page => "prepare_tick_page"
    | .cross => "prepare_cross_record"
    | .position => "prepare_position_record"
    | .residual => "prepare_trader_residual"
  ⟨encode 8 (word op).toNat,name,.registry⟩

variable {α : Type}

def middle (op : Op) (f : Nat → α) : List α :=
  match op with
  | .residual => [f 1,f 2]
  | .position => [f 1,f 2,f 3]
  | _ => [f 1]

abbrev dest (op : Op) := count op - 2
abbrev system (op : Op) := count op - 1

def initial (op : Op) (f : Nat → α) :=
  f 0 :: (middle op f ++ [f (dest op),f (system op)])

theorem inventory (op : Op) : entry op ∈ Engine.table := by
  simp only [Engine.table,List.mem_cons]
  cases op <;> repeat' first | exact Or.inl rfl | apply Or.inr

theorem planSize (op : Op) (f : Nat → α) :
    Rent.allocations (entry op).name = [((middle op f).length+1,(space op).toNat)] ∧
    (entry op).name ≠ "initialize_domain" := by
  cases op <;> exact ⟨rfl,by decide⟩

theorem allRows (s : SvmState) (p : Ptr) (fits : Fits xs len op) :
    BankTable.records s p xs = initial op (row s p xs) := by
  rw [BankTable.records,fits.1]
  cases op <;> rfl

theorem rentMoved (h : Effects s t p xs len op e hash) :
    let g := accPtr p xs 0
    let d := accPtr p xs (dest op)
    let price := cost s (space op)
    price ≤ funds s g ∧ funds t g = funds s g - price ∧ funds t d = price ∧
    funds t g + funds t d = funds s g := by
  cases op <;> exact ⟨h.1,h.2.1,h.2.2.1,h.2.2.2.1⟩

def Created (e : Env) (a out : Raw) (op : Op) :=
  out.account.key = a.account.key ∧ out.account.program = e.runtime.clearing ∧
    out.data.length = (space op).toNat

def Produced (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (op : Op) (e : Env) (hash : Registry.Digest) :=
  let a := row s p xs
  CreateFresh.Ready (a 0) (a (dest op)) (a (system op)) 0 ∧
  ∃ updated out events,
    Registry.dispatch e hash (terms op (args s p xs len)) (initial op a) =
      some (a 0 :: (updated ++ [out,a (system op)]),events) ∧
    Stable (middle op a) updated (middle op (cash xs)) ∧
    Created e (a (dest op)) out op

end Program.BankRegAllocation
