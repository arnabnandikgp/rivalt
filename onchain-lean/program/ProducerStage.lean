import ProducerOpen

namespace Program.ProducerStage
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open BankSetupSearch (base Scratch)
open CreateSingle (Opened Mapping Permitted)
open CreateBank (Allocated cost funds)
open ProducerRegistration (marginSeeds registrationSeeds)
variable {s t u v w args : SvmState} {o d y pid msg count space : Ptr}
    {owner dst sys : Raw} {env : Governance.Env} {seeds : List Bytes}
    {balance : UInt64} {b : UInt8} {ix : Bytes}

open ProducerOpen ProducerSeeds
open BankSetupMap (Service)
variable {seed : SolanaM Ptr}

/-- Runtime evidence for either destination. Its incoming balance may be nonzero. -/
structure Context (s args : SvmState) (o d y pid count space : Ptr) (seed : SolanaM Ptr)
    (env : Governance.Env) (owner dst sys : Raw) (balance : UInt64) (seeds : List Bytes) : Prop where
  step : seed s = .ok (base s) args
  scratch : Scratch s args
  small : count ≤ 5
  link : CreateFresh.Linked s o d y owner dst sys balance
  sign : owner.signer = true
  debit : owner.account.writable = true
  service : Service s args o d y pid count space env owner dst sys seeds
  privilege : Credit s args o d y pid count space dst

def Asked (env : Governance.Env) (owner dst sys : Raw) (balance : UInt64)
    (seeds : List Bytes) (b : UInt8) :=
  CreateFresh.Ready owner dst sys balance ∧ env.derive seeds = some (dst.account.key,b)

def Tried (s args : SvmState) (o d y pid count space : Ptr) (dst : Raw) :=
  ProducerEnroll.fresh d y s = .ok () s ∧ dst.account.writable = true ∧
  ∃ k u w buf amount, MakerInit.derive d pid (base s) count args = .ok k u ∧
    CreateInvoke.Prepared u w o d y pid space buf amount ∧ amount.toNat = cost s space ∧
    ((∃ v, sysInvokeSignedC buf (buf+72) 2 (base s+96) 1 w = .ok 0 v) ↔ amount.toNat ≤ funds s o)

variable (h : Context s args o d y pid count space seed env owner dst sys balance seeds)
include h

theorem reached :
    Tried s args o d y pid count space dst ↔ ∃ k, Asked env owner dst sys balance seeds k := by
  have eq : Tried s args o d y pid count space dst ↔ MakerInitCalls.Tried s args o d y pid count space := by
    have test := checked h.link h.sign h.debit
    constructor
    · rintro ⟨a,b,k,u,w,buf,amount,rest⟩
      exact ⟨k,u,w,buf,amount,test.mpr ⟨a,b⟩,rest⟩
    · rintro ⟨k,u,w,buf,amount,check,rest⟩
      exact ⟨(test.mp check).1,(test.mp check).2,k,u,w,buf,amount,rest⟩
  rw [eq]
  by_cases z : balance = 0
  · subst balance
    rw [MakerInitCalls.tried (BankSetupMap.mapping h.scratch h.small h.link h.service)]
    simp only [BankCreateAttempt.Addressed,Asked,exists_and_left]
  constructor
  · rintro ⟨_,_,_,_,_,check,_⟩
    exact (z ((CreateFresh.fresh h.link).mp check).1.2.2.2.1).elim
  · rintro ⟨_,check,_⟩
    exact (z check.2.2.2.1).elim

theorem allocated (ok : pay o d y pid count space seed s = .ok b t) :
    (Asked env owner dst sys balance seeds b ∧ cost s space ≤ funds s o) ∧
      Allocated t o d pid space owner.account.key env.runtime.clearing (funds s o) (cost s space) := by
  have op := (opened h.step h.link h.sign h.debit h.privilege).mp ok
  have z := ((CreateFresh.fresh h.link).mp op.1).1.2.2.2.1
  subst balance
  obtain ⟨⟨a,c,d⟩,alloc⟩ := CreateSingle.allocation
    (BankSetupMap.mapping h.scratch h.small h.link h.service) op
  exact ⟨⟨⟨a,c⟩,d⟩,alloc⟩

theorem admissible : (∃ t, pay o d y pid count space seed s = .ok b t) ↔
    Asked env owner dst sys balance seeds b ∧ cost s space ≤ funds s o := by
  constructor
  · rintro ⟨t,ok⟩
    exact (allocated h ok).1
  · rintro ⟨⟨ready,addr⟩,room⟩
    have z := ready.2.2.2.1
    subst balance
    obtain ⟨t,ok⟩ := (CreateSingle.admissible
      (BankSetupMap.mapping h.scratch h.small h.link h.service)).mpr ⟨ready,addr,room⟩
    exact ⟨t,(opened h.step h.link h.sign h.debit h.privilege).mpr ok⟩

end Program.ProducerStage
