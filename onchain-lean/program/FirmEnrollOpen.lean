import FirmEnrollPay

namespace Program.FirmEnrollOpen
open Venue Wire
open LeanSVM LeanSVM.Verify CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
open BankWire (message)
open BankTable (descriptor)
open MakerWire (row)
open BankSetupSearch (base Scratch)
open CreateSingle (Opened Mapping Permitted)
open CreateBank (Allocated cost funds)
variable {s t u v w post args : SvmState} {p g o q a b c y pid ix len count : Ptr}
  {gov owner cfg reg cap book sys out : Raw} {e : FirmRule.Env} {xs : List SerializedAccSpec}
  {keys : Nat → Key} {bump : UInt8}
open FirmEnrollRoute
variable {env : Governance.Env}
open FirmEnrollPay

/-- The System runtime cannot report success for a read-only destination. -/
def Credit (s : SvmState) (o b c y pid : Ptr) (book : Raw) :=
  ∀ k u, MakerInit.derive c pid (base s) 2 (argsOf s b) = .ok k u →
    ∀ w buf amount, CreateInvoke.Prepared u w o c y pid 1750 buf amount →
    ∀ t, sysInvokeSignedC buf (buf+72) 2 (base s+96) 1 w = .ok 0 t →
      book.account.writable = true

theorem checked (link : CreateFresh.Linked s o c y owner book sys 0)
    (sign : owner.signer = true) (debit : owner.account.writable = true) :
    Create.fresh o c y s = .ok () s ↔ fresh o c y s = .ok () s ∧ book.account.writable = true := by
  have paid := link.debit.mpr debit
  have sig := link.signed.mpr sign
  have credit := link.credit
  simp only [Create.fresh,fresh,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,requireSigner_ok_iff,
    requireWritable_ok_iff,link.payer.marker]
  constructor
  · rintro ⟨_,⟨_,rfl⟩,_,⟨_,rfl⟩,_,⟨_,rfl⟩,_,⟨mc,rfl⟩,_,⟨yes,rfl⟩,rest⟩
    exact ⟨⟨_,⟨trivial,rfl⟩,_,⟨mc,rfl⟩,rest⟩,credit.mp yes⟩
  rintro ⟨⟨_,⟨_,rfl⟩,_,⟨mc,rfl⟩,rest⟩,yes⟩
  exact ⟨_,⟨trivial,rfl⟩,_,⟨sig,rfl⟩,_,⟨paid,rfl⟩,_,⟨mc,rfl⟩,_,⟨credit.mpr yes,rfl⟩,rest⟩

theorem opened (link : CreateFresh.Linked s o c y owner book sys 0)
    (sign : owner.signer = true) (debit : owner.account.writable = true)
    (credit : Credit s o b c y pid book) :
    pay o b c y pid s = .ok bump t ↔
      Opened s (argsOf s b) t o c y pid (base s) 2 1750 bump := by
  rw [paid,Open,Opened,checked link sign debit]
  constructor
  · rintro ⟨fresh,u,found,call⟩
    obtain ⟨⟨amount,w,buf,ready,step⟩,_⟩ := (CreateInvoke.issued ..).mp call
    exact ⟨⟨fresh,credit bump u found w buf amount ready t step⟩,u,MakerInitSeeds.derived.mp found,call⟩
  · rintro ⟨⟨fresh,_⟩,u,found,call⟩
    exact ⟨fresh,u,MakerInitSeeds.derived.mpr found,call⟩

def runtime (s : SvmState) (env : Governance.Env) (address : List Bytes → Option Key) :
    FirmWriteRule.Runtime :=
  ⟨⟨env.runtime.clearing,address,s.slot,s.unixTimestamp⟩,env.derive,s.rent.lamportsPerByteYear.toNat⟩

theorem price (s : SvmState) (env : Governance.Env) (address : List Bytes → Option Key) :
    cost s 1750 = FirmWriteRule.rent (runtime s env address) := by
  rw [MakerInitFunds.charge s env]
  rfl

end Program.FirmEnrollOpen
