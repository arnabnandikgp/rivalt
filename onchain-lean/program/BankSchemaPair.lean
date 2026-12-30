import BankSchemaBase

namespace Program.BankSchemaPair
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire GovernRoute
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n : Nat}

open Governance GovernInput
variable {e : Governance.Env} {g c d m u a : Raw} {ix : Bytes}
    {gov cfg dom pid mp sp rp code : Ptr}
open BankSchema

variable (h : GovernMarket.Linked s dom mp sp pid e d m u) (pair : Pair e d m u)
include h pair

theorem market (old : byte m 8 ≠ 7) (code : Ptr) :
    Govern.marketState dom mp sp pid code s = .err 6004 s := by
  have bad := BankSchema.bad (width := 83) h.terms h.id h.ms
    (by rw [h.ms];decide) pair.market old 6004
  rw [GovernMarket.parts]
  simp only [GovernMarket.first,GovernMarket.head,Bind.bind,SolanaM.bind,bad]

theorem state (current : byte m 8 = 7) (old : byte u 8 ≠ 7) (code : Ptr) :
    Error (Govern.marketState dom mp sp pid code s) code := by
  have first := (GovernMarket.checked 6004 (e := e) (n := 83) (tag := 0x9ac6e30037d5bedb)
    h.terms h.id h.domainKey h.ms (by rw [h.ms];decide) s).mpr
    ⟨⟨valid (width := 83) h.terms h.ms pair.market current,pair.marketWrite,pair.domain⟩,rfl⟩
  have lookup := GovernLookup.market h.terms h.room h.marketKeyMatch
  obtain ⟨v,step⟩ := lookup.iff.mpr pair.market.address
  have f := lookup.frame v step
  have bad := BankSchema.bad (width := 51) (after h.status f) (keyAfter h.id f) h.ss
    (by rw [h.ss];decide) pair.state old code
  have second : GovernMarket.second mp sp pid code v = .err code v := by
    simp only [GovernMarket.second,GovernMarket.head,Bind.bind,SolanaM.bind,bad]
  rw [GovernMarket.parts]
  apply BankSchema.later first
  rw [GovernMarket.tailStep]
  exact ⟨v,by simp only [Bind.bind,SolanaM.bind,step,second]⟩

theorem accepted (current : byte m 8 = 7) (also : byte u 8 = 7) :
    GovernContract.Pair e d m u :=
  ⟨pair.marketWrite,pair.stateWrite,pair.domain,pair.parent,
    BankSchema.record (width := 83) h.terms h.ms pair.market current,
    BankSchema.record (width := 51) h.status h.ss pair.state also⟩

theorem denied (no : ¬ GovernContract.Pair e d m u) (code : Ptr) :
    Error (Govern.marketState dom mp sp pid code s) (if byte m 8 = 7 then code else 6004) := by
  by_cases ok : byte m 8 = 7
  · rw [ite_eq_left ok]
    exact state h pair ok (fun yes => no (accepted h pair ok yes)) code
  rw [ite_eq_right ok]
  exact ⟨s,market h pair ok code⟩

end Program.BankSchemaPair
