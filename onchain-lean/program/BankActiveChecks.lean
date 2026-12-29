import BankActiveScratch

namespace Program.BankActiveChecks
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open Governance OwnerEvents BankWire BankAuthority BankTable BankActivePost
variable {s t u v : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {keys : Nat → Key} {i j n : Nat}
open BankActiveInput GovernInput GovernCheck
variable {used : Nat} {w : SvmState}
open BankObserved OwnerScratch GovernLookup
variable {q pid d m code : Ptr}
open BankActiveScratch

theorem risk (space : 112 ≤ s.stackSp.toNat) (ok : Govern.risk d m p pid s = .ok () t) :
    Checked s p pid 243 ∧ Frame s t 112 := by
  have header := BankAdminBody.risk ok
  rw [GovernRisk.parts,bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨u,front,lookup⟩ := ok
  have same : u = s := by
    simp only [GovernRisk.inspect,bind_ok_iff,OwnerContext.one,requireWritable_ok_iff,requireKeyEq_ok_iff] at front
    obtain ⟨a,record,b,⟨_,eq1⟩,c,⟨_,eq2⟩,z,⟨_,eq3⟩,rest⟩ := front
    subst z c b
    have eq4 := (BankObserved.header record).2
    subst a
    simp [loadU32,rawLoadU32,loadU8,rawLoadU8,Owner.check,require_ok_iff] at rest
    grind
  subst u
  exact ⟨header,riskKeyFrame space lookup⟩

theorem insurance (space : 88 ≤ s.stackSp.toNat) (ok : Activate.insurance m p pid s = .ok () t) :
    Checked s p pid 92 ∧ Frame s t 88 := by
  have parts : Activate.insurance m p pid =
      (ActivateInsurance.check m p pid >>= fun _ => ActivateInsurance.insKey m p pid >>=
        fun _ => ActivateInsurance.funded (AccountView.dataPtr p)) := by
    simp only [ActivateInsurance.check,ActivateInsurance.insKey,GovernRole.assoc]
    rfl
  rw [parts] at ok
  simp only [bind_ok_iff,OwnerContext.one,ActivateInsurance.check,requireKeyEq_ok_iff] at ok
  obtain ⟨u,⟨z,record,_,eq⟩,v,lookup,last⟩ := ok
  obtain ⟨header,eq2⟩ := BankObserved.header record
  subst u z
  simp [ActivateInsurance.funded,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,require_ok_iff] at last
  obtain ⟨_,eq3⟩ := last
  subst t
  exact ⟨header,insuranceKeyFrame space lookup⟩

theorem layout (space : 96 ≤ s.stackSp.toNat) (ok : ActivateReserves.check d m p pid s = .ok () t) :
    Checked s p pid 64 ∧ Frame s t 96 := by
  have parts : Register.layout p pid =
      (Govern.record p pid 64 0xd6f0d82b7c842afb 6021 >>= fun _ => RegisterLookup.layoutKey p pid) := rfl
  simp only [ActivateReserves.check,parts,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff] at ok
  obtain ⟨u,⟨z,record,lookup⟩,v,⟨_,eq⟩,last⟩ := ok
  obtain ⟨header,eq2⟩ := BankObserved.header record
  subst v z
  simp [loadU32,rawLoadU32,require_ok_iff] at last
  obtain ⟨_,eq3⟩ := last
  subst t
  exact ⟨header,layoutKeyFrame space lookup⟩

end Program.BankActiveChecks
