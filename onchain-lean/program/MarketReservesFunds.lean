import MarketReservesStage
import MarketReservesPlan

namespace Program.MarketReservesFunds
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open MarketReservesRule (Bundle Bumps price total vacant allowed)
open MarketReservesWire (Slots)
open MarketReservesStage (Kind opened Result Conditions)
open MarketReservesPay (Valid)
open CreateBank (funds)
open AccountView (dataPtr keyPtr ownerPtr)
open BankSetupMap (Call)
variable {s t v i f u w : SvmState} {q : Slots} {rt : StartRule.Runtime} {b : Bundle}
    {auth : Ptr} {vb ib fb pb : UInt8}

abbrev token (q : Slots) (auth : Ptr) :=
  CPI.tokenInitializeAccount3 q.token q.vault q.mint (keyPtr auth)

abbrev beginVault (q : Slots) (auth : Ptr) :=
  MarketReserves.vaultOpen q.g q.market q.mint auth q.vault q.token q.sys q.pid

structure Installed (s t : SvmState) (q : Slots) (b : Bundle) : Prop where
  bytes : BytesAt t (dataPtr q.vault) (MarketReservesRule.vault b)
  program : Address.Stored t (ownerPtr q.vault) CreateDomainToken.classic
  width : t.readU64 (q.vault+ABI.accDataLenOffset) = 165
  payer : funds t q.g = funds s q.g
  balance : funds t q.vault = funds s q.vault
  keep : Call s t q.g q.vault 165

/-- The supported domain has an initialized, non-native, classic SPL
mint. Token creates a zero-balance account with the key supplied by
the instruction. Its authority is checked later, independently. -/
structure Bank (s : SvmState) (q : Slots) (auth : Ptr) (rt : StartRule.Runtime) (b : Bundle) : Prop where
  vault : MarketReservesStage.Runtime s q rt b .vault
  available : ∀ vb u, opened q .vault s = .ok vb u → ∃ v, token q auth u = .ok () v
  installed : ∀ vb u v, opened q .vault s = .ok vb u → token q auth u = .ok () v →
    Installed u v q b
  insurance : ∀ vb v, beginVault q auth s = .ok vb v → MarketReservesStage.Runtime v q rt b .insurance
  fees : ∀ vb v ib i, beginVault q auth s = .ok vb v → opened q .insurance v = .ok ib i →
    MarketReservesStage.Runtime i q rt b .fees
  pool : ∀ vb v ib i fb f, beginVault q auth s = .ok vb v → opened q .insurance v = .ok ib i →
    opened q .fees i = .ok fb f → MarketReservesStage.Runtime f q rt b .pool

structure Trace (s v i f t : SvmState) (q : Slots) (auth : Ptr) (vb ib fb pb : UInt8) : Prop where
  vault : beginVault q auth s = .ok vb v
  ins : opened q .insurance v = .ok ib i
  fees : opened q .fees i = .ok fb f
  pool : opened q .pool f = .ok pb t

structure Paid (s v i f t : SvmState) (q : Slots) (rt : StartRule.Runtime) (b : Bundle) : Prop where
  vault : ∃ u, Result s u q rt b .vault ∧ Installed u v q b
  ins : Result v i q rt b .insurance
  fees : Result i f q rt b .fees
  pool : Result f t q rt b .pool
  debit : funds t q.g = funds s q.g - total rt b

abbrev Permitted (s : SvmState) (q : Slots) (rt : StartRule.Runtime) (b : Bundle)
    (vb ib fb pb : UInt8) :=
  rt.find (MarketReservesRule.vaultSeeds b) = some (b.vault.raw.account.key,vb) ∧
  rt.find (MarketReservesRule.insSeeds b) = some (b.ins.raw.account.key,ib) ∧
  rt.find (MarketReservesRule.feeSeeds b) = some (b.fees.raw.account.key,fb) ∧
  rt.find (MarketReservesRule.poolSeeds b) = some (b.pool.raw.account.key,pb) ∧
  vacant b.vault ∧ vacant b.ins ∧ vacant b.fees ∧ vacant b.pool ∧ total rt b ≤ funds s q.g

theorem vault :
    beginVault q auth s = .ok vb v ↔
      ∃ u, opened q .vault s = .ok vb u ∧ token q auth u = .ok () v := by
  simp only [beginVault,MarketReserves.vaultOpen,bind_ok_iff,OwnerContext.one,pure_ok_iff]
  constructor
  · rintro ⟨_,u,take,_,init,rfl,rfl⟩
    exact ⟨u,take,init⟩
  · rintro ⟨u,take,init⟩
    exact ⟨vb,u,take,v,init,rfl,rfl⟩

variable (bank : Bank s q auth rt b) (ok : Valid b.g b.sys)
include bank ok

theorem applied (op : Trace s v i f t q auth vb ib fb pb) :
    Permitted s q rt b vb ib fb pb ∧ Paid s v i f t q rt b := by
  obtain ⟨u,create,init⟩ := vault.mp op.vault
  have inst := bank.installed _ _ _ create init
  obtain ⟨hv,vlt⟩ := MarketReservesStage.applied bank.vault ok create
  obtain ⟨hi,ins⟩ := MarketReservesStage.applied (bank.insurance _ _ op.vault) ok op.ins
  obtain ⟨hf,fee⟩ := MarketReservesStage.applied (bank.fees _ _ _ _ op.vault op.ins) ok op.fees
  obtain ⟨hp,pool⟩ := MarketReservesStage.applied
    (bank.pool _ _ _ _ _ _ op.vault op.ins op.fees) ok op.pool
  have l0 : funds v q.g = funds s q.g - price rt b.vault 165 :=
    inst.payer.trans (MarketReservesStage.paid vlt hv).1
  have l1 : funds i q.g = funds v q.g - price rt b.ins 92 := (MarketReservesStage.paid ins hi).1
  have l2 : funds f q.g = funds i q.g - price rt b.fees 69 := (MarketReservesStage.paid fee hf).1
  have l3 : funds t q.g = funds f q.g - price rt b.pool 88 := (MarketReservesStage.paid pool hp).1
  have j0 : price rt b.vault 165 ≤ funds s q.g := hv.2.2
  have j1 : price rt b.ins 92 ≤ funds v q.g := hi.2.2
  have j2 : price rt b.fees 69 ≤ funds i q.g := hf.2.2
  have j3 : price rt b.pool 88 ≤ funds f q.g := hp.2.2
  exact ⟨⟨hv.1,hi.1,hf.1,hp.1,hv.2.1,hi.2.1,hf.2.1,hp.2.1,by unfold total;omega⟩,
    ⟨⟨u,vlt,inst⟩,ins,fee,pool,by unfold total;omega⟩⟩

theorem possible (can : Permitted s q rt b vb ib fb pb) :
    ∃ v i f t, Trace s v i f t q auth vb ib fb pb := by
  obtain ⟨vkey,ikey,fkey,pkey,ev,ei,ef,ep,budget⟩ := can
  unfold total at budget
  have hv : Conditions s q rt b .vault vb :=
    ⟨vkey,ev,by change price rt b.vault 165 ≤ _;omega⟩
  obtain ⟨u,openV⟩ := MarketReservesStage.possible bank.vault ok hv
  obtain ⟨v,init⟩ := bank.available _ _ openV
  have issued := vault.mpr ⟨u,openV,init⟩
  have l0 : funds v q.g = funds s q.g - price rt b.vault 165 :=
    (bank.installed _ _ _ openV init).payer.trans
      (MarketReservesStage.paid (MarketReservesStage.applied bank.vault ok openV).2 hv).1
  have hi : Conditions v q rt b .insurance ib :=
    ⟨ikey,ei,by change price rt b.ins 92 ≤ _;omega⟩
  have si := bank.insurance _ _ issued
  obtain ⟨i,openI⟩ := MarketReservesStage.possible si ok hi
  have l1 : funds i q.g = funds v q.g - price rt b.ins 92 :=
    (MarketReservesStage.paid (MarketReservesStage.applied si ok openI).2 hi).1
  have hf : Conditions i q rt b .fees fb :=
    ⟨fkey,ef,by change price rt b.fees 69 ≤ _;omega⟩
  have sf := bank.fees _ _ _ _ issued openI
  obtain ⟨f,openF⟩ := MarketReservesStage.possible sf ok hf
  have l2 : funds f q.g = funds i q.g - price rt b.fees 69 :=
    (MarketReservesStage.paid (MarketReservesStage.applied sf ok openF).2 hf).1
  have hp : Conditions f q rt b .pool pb :=
    ⟨pkey,ep,by change price rt b.pool 88 ≤ _;omega⟩
  obtain ⟨t,openP⟩ := MarketReservesStage.possible (bank.pool _ _ _ _ _ _ issued openI openF) ok hp
  exact ⟨v,i,f,t,issued,openI,openF,openP⟩

end Program.MarketReservesFunds
