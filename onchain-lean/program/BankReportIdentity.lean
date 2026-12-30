import BankSampleStep

namespace Program.BankReportIdentity
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

open FundReporter GovernInput OwnerScratch GovernCheck BankActivationClock
variable {r d b pid clk : Ptr} {e : Env} {rep dom auth : Raw}
    (h : View s r d mp b pid clk e rep dom m auth) (valid : Governance.role e dom auth = true)

theorem record (valid : Governance.role e dom auth = true) :
    Header e auth 88 0x9afdf9e918c5db2e ∧ key auth 10 = dom.account.key ∧
      e.derive (GovernAccess.seeds dom auth) = some (auth.account.key,byte auth 9) := by
  simp only [Governance.role,Bool.and_eq_true,beq_iff_eq,
    GovernContract.record_iff,GovernContract.Record,and_assoc] at valid
  obtain ⟨p,q,n,tag,v,addr,dk⟩ := valid
  exact ⟨⟨p,q,n,tag,v⟩,dk,addr⟩

def identity (rep auth : Raw) : Option Ptr :=
  if rep.signer = true then
    if key auth 42 = rep.account.key then none else some 6001
  else some Err.missingRequiredSignature

include h valid in
theorem check : inspect r d b pid s = response s (identity rep auth) := by
  obtain ⟨head,domain,_⟩ := record valid
  have fresh : requireNonDup r Err.invalidAccountData s = .ok () s := (requireNonDup_ok_iff ..).mpr ⟨h.signer,rfl⟩
  unfold identity inspect
  simp only [Bind.bind,SolanaM.bind,fresh]
  by_cases sign : rep.signer = true
  · have ok : requireSigner r Err.missingRequiredSignature s = .ok () s := (requireSigner_ok_iff ..).mpr ⟨h.signed.mpr sign,rfl⟩
    have good := (GovernInput.record (e := e) (t := s) h.info h.id 88
      0x9afdf9e918c5db2e h.size (by rw [h.size];decide) 6001).mpr ⟨head,rfl⟩
    have linked : requireKeyEq (AccountView.dataPtr b+10) (AccountView.keyPtr d) Err.invalidAccountData s = .ok () s :=
      (requireKeyEq_ok_iff ..).mpr ⟨(GovernInput.linked h.info h.domain 10
        (by rw [h.size];decide)).mpr domain,rfl⟩
    simp only [ok,good,linked,sign,ite_true]
    have eq := FundReportInput.same (AccountImage.asKey h.info.bytes 42
      (by rw [h.size];decide)) h.reporter.bytes.data
    rw [show UInt64.ofNat 42 = 42 by rfl] at eq
    simp only [requireKeyEq,Bind.bind,SolanaM.bind,eq,SolanaM.require,beq_iff_eq]
    split <;> rfl
  · have zero := Decidable.byContradiction (mt h.signed.mp sign)
    simp only [requireSigner,AccountView.requireSigner,AccountView.isSigner,rawLoadU8,
      Bind.bind,SolanaM.bind,zero,sign]
    rfl

end Program.BankReportIdentity
