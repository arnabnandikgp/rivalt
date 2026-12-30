import BankDomainMeta

namespace Program.BankDomainStart
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankTable BankAuthority BankSetupSpace CreateBank
open BankCreateWire BankCreateExtra BankCreateRoute
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key} {i j : Nat}

open BankCreateTerms BankCreateFresh BankSetupMap BankObserved GovernInput
open BankMarginStart (BankInput)
open CreateDomainFlow (Slots Trace dom vault ledger total)
open CreateDomainRoute (root)
open CreateDomainLookup (buf domArgs authArgs vaultArgs cashArgs)
open CreateDomainHost
variable {v w z post : SvmState} {db ab vb lb b : UInt8} {n q pid : Ptr} {used k : Nat} {x : Slots}
open BankDomainStage

abbrev layout (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) : Slots :=
  {CreateDomainRoute.slots p xs with pid := OwnerPair.program p xs len}
abbrev number (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  u16 (args s p xs len) 8

structure Shape (xs : List SerializedAccSpec) (pid : Pubkey) (len : Ptr) : Prop where
  fits : Fits xs len .domain
  config : Field xs 1 42 pid
  mint : (descriptor xs 2).isDup = false
  domain : Valid xs 3 8
  signer : (descriptor xs 4).isDup = false
  token : Valid xs 5 8
  cash : Valid xs 6 8
  program : (descriptor xs 7).isDup = false

theorem unique {pid : Pubkey} (sh : Shape xs pid len) : BankOriginal.Unique xs := by
  have cnt : xs.length = 9 := sh.fits.1
  intro i hi
  have rank : i = 0 ∨ i = 1 ∨ i = 2 ∨ i = 3 ∨ i = 4 ∨ i = 5 ∨ i = 6 ∨ i = 7 ∨ i = 8 := by omega
  rcases rank with rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl
  · exact sh.domain.1.payer
  · exact sh.config.original
  · exact sh.mint
  · exact sh.domain.1.dst
  · exact sh.signer
  · exact sh.token.1.dst
  · exact sh.cash.1.dst
  · exact sh.program
  · exact sh.cash.1.sys

open CreateDomainVault (opened initCall Installed)
structure TokenService (v : SvmState) (x : Slots) (e : Env) (o m a d k y : Raw) : Prop where
  bank : CreateFresh.Ready o d y 0 → CreateDomainHost.Token e m k →
    ∀ b r, Create.find x.v x.pid (buf v) 4 (vaultArgs v x.mint x.msg) = .ok b r →
    Bank r x.g x.v x.sys (AccountView.keyPtr x.tok) 165 (buf v) o.account.key e.runtime.token (funds v x.g)
  available : CreateFresh.Ready o d y 0 → CreateDomainHost.Token e m k → CreateDomainGate.allowed m →
    ∀ b r, opened v r x.g x.mint x.v x.tok x.sys x.pid x.msg b →
    ∃ w, initCall x.tok x.v x.mint x.auth r = .ok () w
  installed : ∀ b r w, opened v r x.g x.mint x.v x.tok x.sys x.pid x.msg b →
    initCall x.tok x.v x.mint x.auth r = .ok () w →
    Installed w x.v e m a ∧ funds w x.g = funds r x.g ∧ funds w x.v = funds r x.v

/-- The runtime promises the footprint and remaining stack for calls that
return successfully, even before the final account list is known to be valid. -/
structure Calls (s : SvmState) (x : Slots) : Prop where
  one : ∀ t u db, root x s = .ok () t → dom x t = .ok db u →
    Call t u x.g x.d 82 ∧ 320 ≤ u.stackSp.toNat
  two : ∀ t u v w db ab vb, root x s = .ok () t → dom x t = .ok db u →
    CreateDomainFlow.authority x u = .ok ab v → vault x v = .ok vb w →
    Call v w x.g x.v 165 ∧ 424 ≤ w.stackSp.toNat
  three : ∀ t u v w z db ab vb lb, root x s = .ok () t → Trace t u v w z x db ab vb lb →
    Call w z x.g x.l 76

structure Services (s : SvmState) (x : Slots) (e : Env) (o c m d a r l k y : Raw) (id : UInt16) : Prop where
  cfg : GovernCheck.Derives e c [Creation.seed "cfg"] (GovernLookup.protocolResult s x.cfg x.pid)
  domain : ∀ t, root x s = .ok () t →
    BankRegSearch.Service t (domArgs t x.msg) x.g x.d x.sys x.pid (buf t) 2 82 e o d y (domainSeeds id)
  signer : ∀ t u db, root x s = .ok () t → dom x t = .ok db u →
    e.derive (authSeeds id) = CreateFind.result (buf u) (CreateFind.lookup (authArgs u x.msg) (buf u) 3 x.pid)
  token : ∀ t u v db ab, root x s = .ok () t → dom x t = .ok db u →
    CreateDomainFlow.authority x u = .ok ab v →
    e.derive (vaultSeeds id m) = CreateFind.result (buf v)
      (CreateFind.lookup (vaultArgs v x.mint x.msg) (buf v) 4 x.pid) ∧ TokenService v x e o m a r k y
  cash : ∀ t u v w db ab vb, root x s = .ok () t → dom x t = .ok db u →
    CreateDomainFlow.authority x u = .ok ab v → vault x v = .ok vb w →
    BankRegSearch.Service w (cashArgs w x.msg) x.g x.l x.sys x.pid (buf w) 3 76 e o l y (cashSeeds id)

structure Context (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) : Prop where
  bank : BankInput s p xs len e keys .domain
  room : 1728 ≤ s.stackSp.toNat
  classic : e.runtime.token = CreateDomainToken.classic
  calls : Calls s (layout p xs len)
  service : Shape xs (receiver s p xs len) len →
    let a := row s p xs
    Services s (layout p xs len) e (a 0) (a 1) (a 2) (a 3) (a 4) (a 5) (a 6) (a 7) (a 8) (number s p xs len)

theorem parsed (h : Context s p xs len e keys) (fits : Fits xs len .domain) (post : SvmState) :
    let x := layout p xs len
    CreateWire.entry p s = .ok () post ↔
    ∃ t db u ab v vb w lb z, root x s = .ok () t ∧ Trace t u v w z x db ab vb lb ∧
      CreateDomainRoute.complete x db ab vb lb z = .ok () post := by
  dsimp only
  rw [route h.bank.wire h.bank.selector fits,← CreateDomainRoute.run]
  have eq : body p xs len .domain = CreateDomainRoute.execute (layout p xs len) := by
    simp only [body,CreateDomainRoute.execute,Create.collateral,Create.prepareDomain,CreateDomainRoute.complete,
      CreateDomainGate.check,CreateDomainStore.saveDomain,CreateDomainStore.saveLedger,GovernRole.assoc]
    rfl
  rw [eq]

end Program.BankDomainStart
