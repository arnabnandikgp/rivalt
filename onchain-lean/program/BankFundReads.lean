import BankFinalForm

namespace Program.BankFundReads
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents BankWire BankTable BankAuthority FundFinalAdmission FundFinalRoute
variable {s t u v : SvmState} {p q len size : Ptr} {xs ys : List SerializedAccSpec}
    {e e' : Env} {lookup lookup' : Derive} {keys keys' : Nat → Key}
    {out : FundingWire.Final} {r : Raw}
open BankFinalize
open BankFinalizeResult
variable {a f x m : Raw} {c : RiskWire.Clock} {requested : Nat}
open GovernInput GovernLookup BankObserved BankOriginal
variable {d mp ap fp xp pid : Ptr}
open OwnerScratch GovernCheck BankFinalForm

theorem market (space : 88 ≤ s.stackSp.toNat)
    (ok : Create.marketRecord mp pid s = .ok () t) : Checked s mp pid 83 ∧ Frame s t 88 := by
  change (Govern.record mp pid 83 0x9ac6e30037d5bedb >>= fun _ => marketKey mp pid) s = _ at ok
  rw [bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨_,head,key⟩ := ok
  obtain ⟨check,rfl⟩ := BankObserved.header head
  exact ⟨check,BankLookup.market space key⟩

theorem snapshot (space : 112 ≤ s.stackSp.toNat)
    (ok : Fund.snapshot d mp ap pid s = .ok () t) : Checked s ap pid 243 ∧ Frame s t 112 := by
  rw [FundSnapshot.parts,bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨u,front,key⟩ := ok
  simp only [FundSnapshot.inspect,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff] at front
  obtain ⟨a,head,b,⟨_,eq1⟩,c,⟨_,eq2⟩,rest⟩ := front
  subst c b
  obtain ⟨check,eq⟩ := BankObserved.header head
  subst a
  have same : u = s := by
    simp [loadU32,rawLoadU32,loadU8,rawLoadU8,Owner.check,require_ok_iff] at rest
    grind
  subst u
  exact ⟨check,BankActiveScratch.riskKeyFrame space key⟩

theorem accounts (ok : Fund.accounts mp fp xp pid s = .ok () t) :
    Checked s fp pid 283 ∧ Checked s xp pid 150 := by
  rw [FundAccounts.parts,bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨_,front,_⟩ := ok
  simp only [FundAccounts.inspect,bind_ok_iff,OwnerContext.one] at front
  obtain ⟨_,first,_,second,_⟩ := front
  obtain ⟨check,rfl⟩ := BankObserved.header first
  exact ⟨check,(BankObserved.header second).1⟩

end Program.BankFundReads
