import BankRegRoute

namespace Program.BankRegRule
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankRegWire BankRegExtra BankRegTerms
open Governance BankRegRoute
variable {xs : List SerializedAccSpec} {op : BankRegWire.Op} {e : Env} {hash : Registry.Digest}

def Linked (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (op : Op) (e : Env) (hash : Registry.Digest) : Prop :=
  let a := BankTable.record s p xs
  let x := RegisterTree.slots p xs len
  let bs := args s p xs len
  match op with
  | .root => RegisterRootEntry.Linked s p xs x e
      (a 0) (a 1) (a 2) (a 3) (BankRegTerms.field8 bs) (BankRegTerms.shard bs) len
  | .child => RegisterChildEntry.Linked s p xs x e
      (a 0) (a 1) (a 2) (a 3) (BankRegTerms.field8 bs) (BankRegTerms.path bs) len
  | .page => RegisterPageEntry.Linked s p xs x e
      (a 0) (a 1) (a 2) (a 3) (BankRegTerms.page bs) len
  | .cross => RegisterCrossEntry.Linked s p xs e
      (a 0) (a 1) (a 2) (a 3) len
  | .residual => RegisterResidualEntry.Linked s p xs e
      (a 0) (a 1) (a 2) (a 3) (a 4) len
  | .position => RegisterPositionEntry.Linked s p xs e
      (a 0) (a 1) (a 2) (a 3) (a 4) (a 5) len ∧
      RegisterPosition.agrees hash (a 1) (a 3)

def Rule (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (op : Op) (e : Env) (hash : Registry.Digest) : Prop :=
  let a := BankTable.record s p xs
  let x := RegisterTree.slots p xs len
  let bs := args s p xs len
  match op with
  | .root => RegisterRootEntry.Allowed s x e hash
      (a 0) (a 1) (a 2) (a 3) (BankRegTerms.field8 bs) (BankRegTerms.shard bs)
  | .child => RegisterChildEntry.Allowed s x e hash
      (a 0) (a 1) (a 2) (a 3) (BankRegTerms.field8 bs) (BankRegTerms.path bs)
  | .page => RegisterPageEntry.Allowed s x e hash
      (a 0) (a 1) (a 2) (a 3) (BankRegTerms.page bs)
  | .cross => RegisterCrossEntry.Allowed s x.g e hash
      (a 0) (a 1) (a 2) (a 3)
  | .residual => RegisterResidualEntry.Allowed s x.g e hash
      (a 0) (a 1) (a 2) (a 3) (a 4)
  | .position => RegisterPositionEntry.Allowed s x.g e hash
      (a 0) (a 1) (a 2) (a 3) (a 4) (a 5)

def Effects (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (op : Op) (e : Env) (hash : Registry.Digest) : Prop :=
  let a := BankTable.record s p xs
  let x := RegisterTree.slots p xs len
  let bs := args s p xs len
  match op with
  | .root => RegisterRootEntry.Effects s post x e hash
      (a 0) (a 1) (a 2) (a 3) (BankRegTerms.field8 bs) (BankRegTerms.shard bs)
  | .child => RegisterChildEntry.Effects s post x e hash
      (a 0) (a 1) (a 2) (a 3) (BankRegTerms.field8 bs) (BankRegTerms.path bs)
  | .page => RegisterPageEntry.Effects s post x e hash
      (a 0) (a 1) (a 2) (a 3) (BankRegTerms.page bs)
  | .cross => RegisterCrossEntry.Effects s post x.g (accPtr p xs 2) x.pid e hash
      (a 0) (a 1) (a 2) (a 3)
  | .residual => RegisterResidualEntry.Effects s post x.g (accPtr p xs 3) x.pid e hash
      (a 0) (a 1) (a 2) (a 3) (a 4)
  | .position => RegisterPositionEntry.Effects s post x.g (accPtr p xs 4) x.pid e hash
      (a 0) (a 1) (a 2) (a 3) (a 4) (a 5)

theorem allowed (link : Linked s p xs len op e hash) :
    GovernProof.Success (body p xs len op s) ↔ Rule s p xs len op e hash := by
  cases op
  · exact RegisterRootEntry.acceptedAt link hash
  · exact RegisterChildEntry.acceptedAt link hash
  · exact RegisterPageEntry.acceptedAt link hash
  · exact RegisterCrossEntry.acceptedAt link hash
  · exact RegisterResidualEntry.acceptedAt link hash
  · exact RegisterPositionEntry.acceptedAt link.1 hash link.2

theorem effects (link : Linked s p xs len op e hash)
    (ok : body p xs len op s = .ok () t) :
    Effects s t p xs len op e hash := by
  cases op
  · exact RegisterRootEntry.committedAt link hash ok
  · exact RegisterChildEntry.committedAt link hash ok
  · exact RegisterPageEntry.committedAt link hash ok
  · exact RegisterCrossEntry.committedAt link hash ok
  · exact RegisterResidualEntry.committedAt link hash ok
  · exact RegisterPositionEntry.committedAt link.1 hash link.2 ok

end Program.BankRegRule
