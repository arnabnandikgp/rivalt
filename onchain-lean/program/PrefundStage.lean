import PrefundBank

namespace Program.PrefundStage
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts AccountImage OwnerImage OwnerEvents
open BankSetupSearch (base Scratch preserved)
open CreateSingle (search)
open CreateBank (funds cost)
open PrefundBank (Allocated)
open BankSetupMap (Call)
open CollectSequence (bind)
variable {s args t u : SvmState} {g d y pid count space current : Ptr}
    {owner dst sys : Raw} {env : Governance.Env} {seeds : List Bytes}
    {seed : SolanaM Ptr} {b : UInt8}

abbrev Ready := PrefundBank.Ready

def Asked (env : Governance.Env) (dst : Raw) (seeds : List Bytes) (b : UInt8) :=
  dst.account.writable = true ∧ env.derive seeds = some (dst.account.key,b)

def pay (g d y pid count space current : Ptr) (seed : SolanaM Ptr) : SolanaM UInt8 := do
  let buf ← seed
  let k ← MakerInit.derive d pid buf count
  Prefund.invoke g d y pid space buf current
  return k

structure Service (s args : SvmState) (g d y pid count space : Ptr) (env : Governance.Env)
    (owner dst sys : Raw) (current : Ptr) (seeds : List Bytes) : Prop where
  derives : env.derive seeds = CreateFind.result (base s) (search args (base s) count pid)
  bank : sys.account.key = 0 → sys.executable = true → current ≠ 0 →
    ∀ b, env.derive seeds = some (dst.account.key,b) →
    ∀ u, search args (base s) count pid = .ok 0 u →
    PrefundBank.Bank s (CreateFind.finish u (base s) count) g d y pid space (base s) current
      owner.account.key env.runtime.clearing dst

structure Context (s args : SvmState) (g d y pid count space : Ptr) (seed : SolanaM Ptr)
    (env : Governance.Env) (owner dst sys : Raw) (current : Ptr) (seeds : List Bytes) : Prop where
  step : seed s = .ok (base s) args
  scratch : Scratch s args
  small : count ≤ 5
  link : CreateFresh.Linked s g d y owner dst sys current
  sign : owner.signer = true
  debit : owner.account.writable = true
  positive : current ≠ 0
  system : sys.account.key = 0 ∧ sys.executable = true
  service : Service s args g d y pid count space env owner dst sys current seeds

variable (h : Context s args g d y pid count space seed env owner dst sys current seeds)
include h

theorem derived :
    MakerInit.derive d pid (base s) count args = .ok b t ↔
      env.derive seeds = some (dst.account.key,b) ∧
      ∃ u, search args (base s) count pid = .ok 0 u ∧ t = CreateFind.finish u (base s) count := by
  have room : (base s).toNat+160 ≤ 2^64 :=
    by rw [BankSetupSearch.level h.scratch.room];exact Nat.le_of_lt s.stackSp.toNat_lt
  have image : ∀ w, search args (base s) count pid = .ok 0 w →
      KeyAt w (AccountView.keyPtr d) dst.account.key := by
    intro w ok
    have addr := h.link.dest.address
    exact (OwnerScratch.keepInput addr.bytes addr.above (preserved h.scratch ok).1).data
  rw [MakerInitSeeds.derived,h.service.derives]
  exact CreateFind.returned room h.small image b t

theorem found (hit : env.derive seeds = some (dst.account.key,b)) :
    ∃ t, MakerInit.derive d pid (base s) count args = .ok b t := by
  have success := hit
  rw [h.service.derives] at success
  have witness : ∃ u, search args (base s) count pid = .ok 0 u := by
    cases eq : search args (base s) count pid with
    | err => rw [eq] at success;contradiction
    | ok rc u =>
      rw [eq,CreateFind.result] at success
      split at success
      · next zero => exact ⟨u,by rw [zero]⟩
      · contradiction
  obtain ⟨u,call⟩ := witness
  exact ⟨_,(derived h).mpr ⟨hit,u,call,rfl⟩⟩

theorem services (ok : MakerInit.derive d pid (base s) count args = .ok b t) :
    env.derive seeds = some (dst.account.key,b) ∧ cost t space = cost s space ∧
    PrefundBank.Bank s t g d y pid space (base s) current owner.account.key env.runtime.clearing dst := by
  obtain ⟨hit,u,step,rfl⟩ := (derived h).mp ok
  refine ⟨hit,?_,h.service.bank h.system.1 h.system.2 h.positive b hit u step⟩
  unfold cost
  change Rent.minimum (CreateRent.schedule u.rent) space.toNat = _
  rw [(preserved h.scratch step).2]

theorem opened : pay g d y pid count space current seed s = .ok b t ↔
    ∃ v, MakerInit.derive d pid (base s) count args = .ok b v ∧
      Prefund.invoke g d y pid space (base s) current v = .ok () t := by
  rw [pay,bind h.step]
  simp only [bind_ok_iff,OwnerContext.one,pure_ok_iff]
  constructor
  · rintro ⟨k,v,op,w,invoke,rfl,rfl⟩
    exact ⟨v,op,invoke⟩
  · rintro ⟨v,op,invoke⟩
    exact ⟨b,v,op,t,invoke,rfl,rfl⟩

theorem allocated (ok : pay g d y pid count space current seed s = .ok b t) :
    (Asked env dst seeds b ∧ Ready dst ∧ cost s space - current.toNat ≤ funds s g) ∧
      Allocated t g d pid space owner.account.key env.runtime.clearing (funds s g)
        (cost s space - current.toNat) current.toNat ∧ Call s t g d space := by
  obtain ⟨v,derive,invoke⟩ := (opened h).mp ok
  obtain ⟨hit,price,bank⟩ := services h derive
  obtain ⟨⟨writable,empty,enough⟩,post⟩ := PrefundBank.created bank invoke
  rw [← price]
  exact ⟨⟨⟨writable,hit⟩,empty,enough⟩,post⟩

theorem admissible : (∃ t, pay g d y pid count space current seed s = .ok b t) ↔
    Asked env dst seeds b ∧ Ready dst ∧ cost s space - current.toNat ≤ funds s g := by
  constructor
  · rintro ⟨t,ok⟩
    exact (allocated h ok).1
  · rintro ⟨⟨writable,hit⟩,empty,enough⟩
    obtain ⟨v,derive⟩ := found h hit
    obtain ⟨_,price,bank⟩ := services h derive
    obtain ⟨t,op⟩ := (PrefundBank.funded bank).mpr ⟨writable,empty,by rw [price];exact enough⟩
    exact ⟨t,(opened h).mpr ⟨v,derive,op⟩⟩

def Tried (s args : SvmState) (g d y pid count space current : Ptr) (dst : Raw) :=
  dst.account.writable = true ∧
    ∃ b v required r, MakerInit.derive d pid (base s) count args = .ok b v ∧
      Create.rent space v = .ok required r ∧ required.toNat = cost s space ∧
      if current < required then ∃ buf w, Prefund.transferBuffer g d y (required-current) r = .ok buf w
      else ∃ buf w, Prefund.allocateBuffer d y space r = .ok buf w

theorem reached : Tried s args g d y pid count space current dst ↔ ∃ k, Asked env dst seeds k := by
  constructor
  · rintro ⟨writable,b,v,_,_,op,_⟩
    exact ⟨b,writable,((derived h).mp op).1⟩
  · rintro ⟨b,writable,hit⟩
    obtain ⟨v,op⟩ := found h hit
    obtain ⟨_,price,bank⟩ := services h op
    have p := CreateRent.payment bank.layout space
    cases rent : Create.rent space v with
    | err code t =>
      rw [rent] at p
      exact (p.1 bank.supported).elim
    | ok req r =>
      refine ⟨writable,b,v,req,r,op,rent,(PrefundBank.price bank rent).trans price,?_⟩
      split
      · exact ⟨_,_,rfl⟩
      · exact ⟨_,_,rfl⟩

end Program.PrefundStage
