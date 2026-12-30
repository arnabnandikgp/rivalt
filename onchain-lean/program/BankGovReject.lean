import BankGovWire

namespace Program.BankGovReject
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankTrace BankGovWire

theorem next (q : Ptr) : Silent (AccountView.nextCursor q) := by
  intro v
  simp only [AccountView.nextCursor,Bind.bind,SolanaM.bind,rawLoadU8]
  split <;> rfl

theorem role (d a pid : Ptr) : Silent (GovernRole.context d a pid) := by
  rw [GovernAccess.parts]
  apply BankTrace.bind (BankAdminCheck.owned _ _ _ _ _ _)
  intro
  unfold GovernLookup.roleKey
  iterate 8
    apply BankTrace.bind (fun _ => rfl)
    intro
  exact BankAdminCheck.address _ _ _ _ _

theorem validation (q pid needed : Ptr) : Silent (GovernWire.validate q pid needed) := by
  unfold GovernWire.validate
  apply BankTrace.bind (next _)
  intro
  apply BankTrace.bind (next _)
  intro
  apply BankTrace.bind (next _)
  intro
  apply BankTrace.bind (BankAdminCheck.authority _ _ _ _)
  intro
  split
  · apply BankTrace.bind (role _ _ _)
    exact fun _ _ => rfl
  apply BankTrace.bind (next _)
  intro
  apply BankTrace.bind (BankAdminCheck.market _ _ _ _ _)
  intro
  split
  · apply BankTrace.bind
    · unfold Govern.live
      apply BankTrace.bind (fun _ => rfl)
      exact fun _ => BankTrace.require _ _
    intro
    apply BankTrace.bind (next _)
    exact fun _ => BankAdminQuiet.risk _ _ _ _
  exact fun _ => rfl

theorem failure (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len code : Ptr) :
    ∃ c t, denied s p xs len code = .err c t ∧ traceOf t = traceOf s := by
  unfold denied
  split
  · let pid := OwnerPair.program p xs len
    let n := GovernWire.count (s.readU64 (OwnerPair.message p xs))
    have silent := validation p pid n s
    change ∃ c t, GovernWire.reject p pid n code s = .err c t ∧ _
    simp only [GovernWire.reject,Bind.bind,SolanaM.bind]
    cases h : GovernWire.validate p pid n s with
    | err c t => rw [h] at silent;exact ⟨c,t,rfl,silent⟩
    | ok _ t => rw [h] at silent;exact ⟨code,t,rfl,silent⟩
  exact ⟨code,s,rfl,rfl⟩

end Program.BankGovReject
