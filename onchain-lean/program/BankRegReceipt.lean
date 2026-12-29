import BankRegRule

namespace Program.BankRegReceipt
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankRegWire BankRegExtra BankRegRule
open Governance BankRegRoute
variable {xs : List SerializedAccSpec} {op : BankRegWire.Op} {e : Env} {hash : Registry.Digest}

def Request (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (op : Op) (e : Env) (hash : Registry.Digest) :=
  Fits xs len op ∧ Rule s p xs len op e hash

def Receipt (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (op : Op) (e : Env) (hash : Registry.Digest) (result : SvmStep Unit) :=
  match result with
  | .ok () post => Request s p xs len op e hash ∧ Effects s post p xs len op e hash
  | .err _ _ => ¬ Request s p xs len op e hash ∧ OwnerReceipt.visible s result = s

variable (h : BankObserved.Input s p xs len) (tag : Selector s p xs len op)
    (link : Fits xs len op → Linked s p xs len op e hash)
include h tag link

theorem decision :
    GovernProof.Success (RegisterWire.entry p s) ↔ Request s p xs len op e hash := by
  rw [iff_body h tag]
  exact ⟨fun ⟨fits,ok⟩ => ⟨fits,(allowed (link fits)).mp ok⟩,
    fun ⟨fits,rule⟩ => ⟨fits,(allowed (link fits)).mpr rule⟩⟩

theorem refused : (¬ Request s p xs len op e hash) ↔
    ∃ code v, RegisterWire.entry p s = .err code v ∧
      OwnerReceipt.visible s (RegisterWire.entry p s) = s := by
  rw [← decision h tag link]
  refine ⟨BankShape.rollback,?_⟩
  rintro ⟨_,_,bad,_⟩ ⟨_,ok⟩
  rw [bad] at ok
  contradiction

theorem complete :
    Receipt s p xs len op e hash (RegisterWire.entry p s) := by
  cases result : RegisterWire.entry p s with
  | ok v post =>
    have req := (decision h tag link).mp ⟨post,result⟩
    rw [route h tag req.1] at result
    exact ⟨req,effects (link req.1) result⟩
  | err c scratch =>
    exact ⟨(refused h tag link).mpr ⟨c,scratch,result,by rw [result];rfl⟩,rfl⟩

end Program.BankRegReceipt
