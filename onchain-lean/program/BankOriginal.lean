import BankAdminBody

namespace Program.BankOriginal
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire GovernRoute
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n : Nat}

open GovernInput BankTable
variable {u v : SvmState} {q pid width tag code : Ptr} {used : Nat} {e : Governance.Env}
open BankObserved
open OwnerScratch OwnerEvents GovernLookup
open BankParents
open BankBody BankAdminCount

def Unique (xs : List SerializedAccSpec) :=
  ∀ i, i < xs.length → (descriptor xs i).isDup = false

theorem original {id : Pubkey} (shape : Body xs id) : Unique xs := by
  obtain ⟨base,suffix⟩ := shape
  intro i idx
  cases i with
  | zero => exact base.first
  | succ i =>
    cases i with
    | zero => exact base.config.original
    | succ i =>
      cases i with
      | zero => exact base.domain.original
      | succ i =>
        rcases suffix with ⟨count,role⟩ | ⟨pair,count⟩
        · have : i = 0 := by omega
          subst i
          exact role.original
        cases i with
        | zero => exact pair.market.original
        | succ i =>
          cases i with
          | zero => exact pair.state.original
          | succ i =>
            rcases count with n | ⟨n,risk⟩
            · omega
            have : i = 0 := by omega
            subst i
            exact risk.original

variable (h : BankObserved.Input s p xs len)
include h

theorem table (shape : Body xs (receiver s p xs len)) : Table s p xs len :=
  ⟨h.wire,h.low,original shape⟩

theorem refused (no : ¬Body xs (receiver s p xs len)) :
    ∃ code post, Govern.entry p s = .err code post ∧ traceOf post = traceOf s ∧
      OwnerReceipt.visible s (Govern.entry p s) = s := by
  obtain ⟨code,post,err,rollback⟩ := BankShape.rollback (s := s)
    (show ¬ GovernProof.Success (Govern.entry p s) from
      fun ⟨_,ok⟩ => no (BankAdminBody.required h ok))
  exact ⟨code,post,err,(BankAdminTrace.refused h.wire err).1,rollback⟩

theorem duplicate (idx : i < xs.length) (dup : (descriptor xs i).isDup = true) :
    ∃ code post, Govern.entry p s = .err code post ∧ traceOf post = traceOf s ∧
      OwnerReceipt.visible s (Govern.entry p s) = s :=
  refused h (fun shape => Bool.noConfusion (dup.symm.trans (original shape i idx)))

end Program.BankOriginal
