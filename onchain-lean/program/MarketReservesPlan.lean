import MarketReservesRule

namespace Program.MarketReservesPlan
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open MarketReservesRule
variable {b : Bundle} {rt : StartRule.Runtime} {msg : Bytes} {k : Bumps} {out : List Row}

abbrev Found (rt : StartRule.Runtime) (b : Bundle) (k : Bumps) :=
  rt.find (vaultSeeds b) = some (b.vault.raw.account.key,k.vault) ∧
  rt.find (insSeeds b) = some (b.ins.raw.account.key,k.ins) ∧
  rt.find (feeSeeds b) = some (b.fees.raw.account.key,k.fees) ∧
  rt.find (poolSeeds b) = some (b.pool.raw.account.key,k.pool) ∧
  rt.find (authSeeds b) = some (b.auth.raw.account.key,k.auth)

theorem hit : bumps rt b = some k ↔ Found rt b k := by
  simp only [bumps,Bind.bind,Option.bind_eq_some_iff,guard]
  constructor
  · rintro ⟨⟨v,vb⟩,hv,⟨i,ib⟩,hi,⟨f,fb⟩,hf,⟨p,pb⟩,hp,⟨a,ab⟩,ha,_,ok,done⟩
    simp only at ok
    split at ok
    · next eq =>
      obtain ⟨rfl,rfl,rfl,rfl,rfl⟩ := eq
      cases done
      exact ⟨hv,hi,hf,hp,ha⟩
    · contradiction
  · rintro ⟨hv,hi,hf,hp,ha⟩
    rw [hv,hi,hf,hp,ha]
    exact ⟨_,rfl,_,rfl,_,rfl,_,rfl,_,rfl,(),by simp,rfl⟩

abbrev Admit (rt : StartRule.Runtime) (msg : Bytes) (b : Bundle) (k : Bumps) :=
  selected msg ∧ distinct b ∧ header rt b ∧ allowed rt b ∧ parents rt b ∧ Found rt b k

theorem attempted : attempt rt msg (rows b) = some out ↔
    ∃ k, Admit rt msg b k ∧ rows (result rt b k) = out := by
  change (do
    guard (selected msg ∧ distinct b ∧ header rt b ∧ allowed rt b ∧ parents rt b)
    let k ← bumps rt b
    return rows (result rt b k) : Option (List Row)) = some out ↔ _
  simp only [Bind.bind,Option.bind_eq_some_iff,guard,hit]
  split
  · next yes =>
    obtain ⟨a,d,h,v,p⟩ := yes
    simp [Admit]
    exact ⟨fun ⟨k,f,e⟩ => ⟨k,⟨a,d,h,v,p,f⟩,e⟩,fun ⟨k,⟨_,_,_,_,_,f⟩,e⟩ => ⟨k,f,e⟩⟩
  · next no =>
    constructor
    · simp
    · rintro ⟨_,⟨a,d,h,v,p,_⟩,_⟩
      exact (no ⟨a,d,h,v,p⟩).elim

end Program.MarketReservesPlan
