import BankSchemaPair

namespace Program.BankSchemaGate
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire GovernRoute
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n : Nat}

open Governance GovernInput
variable {e : Governance.Env} {g c d m u a : Raw} {ix : Bytes}
    {gov cfg dom pid mp sp rp code : Ptr}
open BankSchema

def prefixCode (c d m u : Raw) (stateCode : Ptr) : Option Ptr :=
  if byte c 8 ≠ 7 ∨ byte d 8 ≠ 7 ∨ byte m 8 ≠ 7 then some 6004
  else if byte u 8 ≠ 7 then some stateCode else none

def start (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) : SolanaM Unit := do
  root p xs len
  terms p xs len

variable (h : GovernGate.Linked s p xs len e g c d m u ix)

include h in
theorem linked (ok : root p xs len s = .ok () t) :
    GovernMarket.Linked t (accPtr p xs 2) (accPtr p xs 3) (accPtr p xs 4)
      (OwnerPair.program p xs len) e d m u := by
  have f := (GovernRoot.authority h.authority).frame _ ok
  have := f.level
  have := h.space
  exact ⟨by omega,keyAfter h.authority.id f,keyAfter h.authority.domainImage.info.address f,
    after h.market f,after h.status f,h.ms,h.ss,h.marketMatch t ok,fun v => h.stateMatch t v ok⟩

variable (base : Base e g c d) (pair : Pair e d m u)
include h base pair

theorem check :
    match prefixCode c d m u (if xs.length = 6 then 6007 else 6004) with
    | some code => Error (start p xs len s) code
    | none => GovernContract.Root e g c d ∧ GovernContract.Pair e d m u := by
  by_cases cfgOk : byte c 8 = 7
  case neg =>
    simp [prefixCode,Ne,cfgOk,start]
    apply BankSchema.before
    exact ⟨s,BankSchemaBase.protocol h.authority base cfgOk⟩
  by_cases domOk : byte d 8 = 7
  case neg =>
    simp [prefixCode,Ne,domOk,start]
    apply BankSchema.before
    exact BankSchemaBase.domain h.authority base cfgOk domOk
  have auth := BankSchemaBase.accepted h.authority base cfgOk domOk
  obtain ⟨v,ok⟩ := (GovernRoot.authority h.authority).iff.mpr auth
  have view := linked h ok
  by_cases mOk : byte m 8 = 7
  case neg =>
    simp [prefixCode,Ne,mOk,start]
    apply BankSchema.later (f := root p xs len) ok
    exact ⟨v,BankSchemaPair.market view pair mOk _⟩
  by_cases uOk : byte u 8 = 7
  · simp [prefixCode,Ne,cfgOk,domOk,mOk,uOk]
    exact ⟨auth,BankSchemaPair.accepted view pair mOk uOk⟩
  simp [prefixCode,Ne,cfgOk,domOk,mOk,uOk,start]
  apply BankSchema.later (f := root p xs len) ok
  exact BankSchemaPair.state view pair mOk uOk _

end Program.BankSchemaGate
