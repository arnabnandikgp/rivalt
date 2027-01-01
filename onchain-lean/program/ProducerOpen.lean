import ProducerSeeds

namespace Program.ProducerOpen
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open BankSetupSearch (base Scratch)
open CreateSingle (Opened Mapping Permitted)
open CreateBank (Allocated cost funds)
open ProducerRegistration (marginSeeds registrationSeeds)
variable {s t u v w args : SvmState} {o d y pid msg count space : Ptr}
    {owner dst sys : Raw} {env : Governance.Env} {seeds : List Bytes}
    {balance : UInt64} {b : UInt8} {ix : Bytes}

open ProducerSeeds

/-- Privilege rejection happens before entering System. The executable
checks payer authority upfront and relies on the runtime for the destination. -/
def Credit (s args : SvmState) (o d y pid count space : Ptr) (dst : Raw) :=
  ∀ k u, MakerInit.derive d pid (base s) count args = .ok k u →
    ∀ w buf amount, CreateInvoke.Prepared u w o d y pid space buf amount →
    ∀ t, sysInvokeSignedC buf (buf+72) 2 (base s+96) 1 w = .ok 0 t →
      dst.account.writable = true

theorem stationary (ok : ProducerEnroll.fresh d y s = .ok () t) : t = s := by
  simp only [ProducerEnroll.fresh,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff] at ok
  obtain ⟨_,⟨_,rfl⟩,_,⟨_,rfl⟩,_,check,rest⟩ := ok
  obtain ⟨rfl,_⟩ := CPI.checkSystemProg_sound _ _ _ check
  simp only [AccountView.isExecutable,Owner.check,require_ok_iff,requireKeyEq_ok_iff,
    AccountView.lamports,AccountView.dataLen,rawLoadU64,rawLoadU8,bind_ok_iff,pure_ok_iff,
    SvmStep.ok.injEq] at rest
  grind

theorem checked (link : CreateFresh.Linked s o d y owner dst sys balance)
    (sign : owner.signer = true) (debit : owner.account.writable = true) :
    Create.fresh o d y s = .ok () s ↔ ProducerEnroll.fresh d y s = .ok () s ∧
      dst.account.writable = true := by
  have paid := link.debit.mpr debit
  have sig := link.signed.mpr sign
  have credit := link.credit
  simp only [Create.fresh,ProducerEnroll.fresh,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,
    requireSigner_ok_iff,requireWritable_ok_iff,link.payer.marker]
  constructor
  · rintro ⟨_,⟨_,rfl⟩,_,⟨_,rfl⟩,_,⟨_,rfl⟩,_,⟨mc,rfl⟩,_,⟨yes,rfl⟩,rest⟩
    exact ⟨⟨_,⟨mc,rfl⟩,rest⟩,credit.mp yes⟩
  rintro ⟨⟨_,⟨mc,rfl⟩,rest⟩,yes⟩
  exact ⟨_,⟨trivial,rfl⟩,_,⟨sig,rfl⟩,_,⟨paid,rfl⟩,_,⟨mc,rfl⟩,_,⟨credit.mpr yes,rfl⟩,rest⟩

theorem opened {seed : SolanaM Ptr} (step : seed s = .ok (base s) args)
    (link : CreateFresh.Linked s o d y owner dst sys balance)
    (sign : owner.signer = true) (debit : owner.account.writable = true)
    (credit : Credit s args o d y pid count space dst) :
    pay o d y pid count space seed s = .ok b t ↔
      Opened s args t o d y pid (base s) count space b := by
  rw [pay,bind_ok_iff,OwnerContext.one,Opened,checked link sign debit]
  constructor
  · rintro ⟨w,check,body⟩
    have idem := stationary check
    subst w
    rw [MakerClock.bind step,bind_ok_iff] at body
    obtain ⟨k,v,found,call⟩ := body
    rw [bind_ok_iff,OwnerContext.one] at call
    obtain ⟨post,op,last⟩ := call
    rw [pure_ok_iff] at last
    obtain ⟨rfl,rfl⟩ := last
    obtain ⟨⟨amount,w,buf,ready,rc⟩,_⟩ := (CreateInvoke.issued ..).mp op
    exact ⟨⟨check,credit _ v found w buf amount ready _ rc⟩,v,MakerInitSeeds.derived.mp found,op⟩
  · rintro ⟨⟨check,_⟩,v,found,call⟩
    refine ⟨s,check,?_⟩
    rw [MakerClock.bind step,MakerClock.bind (MakerInitSeeds.derived.mpr found),MakerClock.bind call]
    rfl

end Program.ProducerOpen
