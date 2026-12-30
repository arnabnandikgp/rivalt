import BankRegTree

namespace Program.BankRegAuth
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankRegWire BankRegExtra BankRegTerms BankRegRule BankTable BankAuthority
open BankRegRoute BankWire BankObserved
variable {xs : List SerializedAccSpec} {e : Env} {hash : Registry.Digest}
open BankRegTree RegisterLookup GovernCheck
variable {kind : Kind}

def Lookup (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (kind : Kind) :=
  let a := row s p xs 1
  let src := accPtr p xs 1
  let pid := OwnerPair.program p xs len
  match kind with
  | .root =>
    Derives e a [Creation.seed "risk_layout",field a 42 4] (layoutResult s src pid)
  | _ =>
    Derives e a [Creation.seed "rdir",field a 10 4,[byte a 14],field a 15 2,
      [byte a 17],field a 18 8] (directoryResult s src pid)

structure Inputs (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (kind : Kind) : Prop where
  wire : BankObserved.Input s p xs len
  tag : Selector s p xs len (selector kind)
  id : program s p xs len = e.runtime.clearing
  passive : (descriptor xs 1).owner = receiver s p xs len → (descriptor xs 1).isExecutable = 0
  lookup : Shape xs (receiver s p xs len) len kind → Lookup s p xs len e kind

variable (h : Inputs s p xs len e kind) (sh : Shape xs (receiver s p xs len) len kind)
include h sh

theorem source :
    GovernInput.Image s (accPtr p xs 1) (row s p xs 1) ∧
    Address.Stored s (OwnerPair.program p xs len) e.runtime.clearing ∧
    (row s p xs 1).data.length = (sourceWidth kind).toNat := by
  have table := BankRegTree.table h.wire sh
  have member : 1 < xs.length := by rw [arity sh];decide
  have part := image table (n := (sourceWidth kind).toNat) ⟨member,sh.parent.width,h.passive sh.parent.owner⟩
  have id := (BankLayout.instruction h.wire.wire h.wire.low).2.2
  rw [h.id] at id
  exact ⟨part,id,BankTable.size.trans sh.parent.width⟩

theorem layout (root : kind = .root) :
    RegisterGuard.Layout s (accPtr p xs 1) (OwnerPair.program p xs len) e (row s p xs 1) := by
  subst kind
  obtain ⟨im,id,size⟩ := source h sh
  exact ⟨im,id,size,by have := h.wire.room;omega,h.lookup sh⟩

theorem directory (other : kind ≠ .root) :
    RegisterGuard.Directory s (accPtr p xs 1) (OwnerPair.program p xs len) e (row s p xs 1) := by
  obtain ⟨im,id,size⟩ := source h sh
  have addr := h.lookup sh
  cases kind
  · contradiction
  all_goals exact ⟨im,id,size,by have := h.wire.room;omega,addr⟩

end Program.BankRegAuth
