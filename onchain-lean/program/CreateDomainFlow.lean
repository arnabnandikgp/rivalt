import CreateDomainVault

namespace Program.CreateDomainFlow
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance CreateFresh CreateBank CreateDomainHost CreateDomainLookup

/-! The domain and cash accounts are clearing-owned. The middle
allocation is token-owned. Budget admission follows the order of calls. -/

structure Slots where
  g : Ptr
  cfg : Ptr
  mint : Ptr
  d : Ptr
  auth : Ptr
  v : Ptr
  l : Ptr
  tok : Ptr
  sys : Ptr
  pid : Ptr
  msg : Ptr

abbrev dom (x : Slots) := Create.domainAccount x.g x.d x.sys x.pid x.msg
abbrev authority (x : Slots) := Create.vaultAuthority x.auth x.pid x.msg
abbrev vault (x : Slots) :=
  Create.vaultAccount x.g x.mint x.auth x.v x.tok x.sys x.pid x.msg
abbrev ledger (x : Slots) := Create.cashAccount x.g x.l x.sys x.pid x.msg
abbrev total (s : SvmState) := cost s 82 + cost s 165 + cost s 76

structure Trace (s u v w z : SvmState) (x : Slots) (db ab vb lb : UInt8) : Prop where
  domain : dom x s = .ok db u
  signer : authority x u = .ok ab v
  token : vault x v = .ok vb w
  cash : ledger x w = .ok lb z

structure Context (s : SvmState) (x : Slots) (e : Env) (o m d a p l k y : Raw) (id : UInt16) : Prop where
  domain : CreateSingle.Mapping s (domArgs s x.msg) x.g x.d x.sys x.pid (buf s) 2 82
    e o d y (domainSeeds id)
  signer : ∀ db u, dom x s = .ok db u →
    u.mem x.auth = ABI.nonDupMarker ∧ Lookup (authArgs u x.msg) x.auth x.pid (buf u) 3 e a (authSeeds id)
  token : ∀ db u ab v, dom x s = .ok db u → authority x u = .ok ab v →
    CreateDomainVault.View v x.g x.mint x.auth x.v x.tok x.sys x.pid x.msg e o m a p k y id ∧
    v.rent = s.rent ∧ funds v x.g = funds u x.g
  cash : ∀ db u ab v vb w, dom x s = .ok db u → authority x u = .ok ab v → vault x v = .ok vb w →
    CreateSingle.Mapping w (cashArgs w x.msg) x.g x.l x.sys x.pid (buf w) 3 76
      e o l y (cashSeeds id) ∧ w.rent = s.rent

def Permitted (s : SvmState) (x : Slots) (e : Env) (o m d a p l k y : Raw)
    (id : UInt16) (db ab vb lb : UInt8) :=
  Ready o d y 0 ∧ Ready o p y 0 ∧ Ready o l y 0 ∧ CreateDomainHost.Token e m k ∧
  Addresses e m d a p l id db ab vb lb ∧ total s ≤ funds s x.g

structure Allocations (s u v w z : SvmState) (x : Slots) (e : Env) (o m a : Raw) (vb : UInt8) : Prop where
  domain : Allocated u x.g x.d x.pid 82 o.account.key e.runtime.clearing (funds s x.g) (cost s 82)
  owner : funds v x.g = funds u x.g
  token : ∃ r, CreateDomainVault.opened v r x.g x.mint x.v x.tok x.sys x.pid x.msg vb ∧
    CreateDomainVault.initCall x.tok x.v x.mint x.auth r = .ok () w ∧
    Allocated r x.g x.v (AccountView.keyPtr x.tok) 165 o.account.key e.runtime.token
      (funds v x.g) (cost s 165)
  image : CreateDomainVault.Installed w x.v e m a
  vaultCredit : funds w x.v = cost s 165
  ledger : Allocated z x.g x.l x.pid 76 o.account.key e.runtime.clearing (funds w x.g) (cost s 76)
  debit : funds z x.g = funds s x.g - total s

variable {s u v w z : SvmState} {x : Slots} {e : Env} {o m d a p l k y : Raw}
    {id : UInt16} {db ab vb lb : UInt8}

theorem paid (h : Context s x e o m d a p l k y id) (op : Trace s u v w z x db ab vb lb) :
    Permitted s x e o m d a p l k y id db ab vb lb ∧ Allocations s u v w z x e o m a vb := by
  obtain ⟨⟨rd,kd,paidD⟩,cfg⟩ := CreateSingle.allocation h.domain ((domStep h.domain.input).mp op.domain)
  obtain ⟨marker,lookup⟩ := h.signer db u op.domain
  have ka := (CreateDomainLookup.auth marker lookup ab).mp ⟨v,op.signer⟩
  obtain ⟨tok,rentV,g⟩ := h.token db u ab v op.domain op.signer
  obtain ⟨rv,checked,kv,paidV,deb,cred,image,call⟩ := CreateDomainVault.committed tok op.token
  obtain ⟨cash,rentW⟩ := h.cash db u ab v vb w op.domain op.signer op.token
  obtain ⟨⟨rl,kl,paidL⟩,account⟩ := CreateSingle.allocation cash ((cashStep cash.input).mp op.cash)
  have priceV : cost v 165 = cost s 165 := by unfold cost;rw [rentV]
  have priceL : cost w 76 = cost s 76 := by unfold cost;rw [rentW]
  rw [priceV] at paidV deb cred call
  rw [priceL] at paidL account
  rw [g,cfg.debit] at paidV deb
  rw [deb] at paidL
  refine ⟨⟨rd,rv,rl,checked,⟨kd,ka,kv,kl⟩,by unfold total;omega⟩,
    cfg,g,call,image,cred,account,?_⟩
  rw [account.debit,deb,Nat.sub_sub,Nat.sub_sub,← Nat.add_assoc]

theorem funded (h : Context s x e o m d a p l k y id) (allowed : CreateDomainGate.allowed m)
    (can : Permitted s x e o m d a p l k y id db ab vb lb) :
    ∃ u v w z, Trace s u v w z x db ab vb lb := by
  obtain ⟨rd,rv,rl,checked,⟨kd,ka,kv,kl⟩,budget⟩ := can
  unfold total at budget
  obtain ⟨u,op⟩ := (CreateSingle.admissible (b := db) h.domain).mpr ⟨rd,kd,by omega⟩
  have cfg := (CreateSingle.allocation h.domain op).2
  have dc := (domStep h.domain.input).mpr op
  obtain ⟨marker,lookup⟩ := h.signer db u dc
  obtain ⟨v,sign⟩ := (CreateDomainLookup.auth marker lookup ab).mpr ka
  obtain ⟨tok,rentV,g⟩ := h.token db u ab v dc sign
  have priceV : cost v 165 = cost s 165 := by unfold cost;rw [rentV]
  have left : cost v 165 ≤ funds v x.g := by rw [priceV,g,cfg.debit];omega
  obtain ⟨w,call⟩ := CreateDomainVault.accepted tok rv checked allowed kv left
  have debit := (CreateDomainVault.committed tok call).2.2.2.2.1
  obtain ⟨cash,rentW⟩ := h.cash db u ab v vb w dc sign call
  have priceL : cost w 76 = cost s 76 := by unfold cost;rw [rentW]
  have enough : cost w 76 ≤ funds w x.g := by rw [priceL,debit,priceV,g,cfg.debit];omega
  obtain ⟨z,c⟩ := (CreateSingle.admissible (b := lb) cash).mpr ⟨rl,kl,enough⟩
  exact ⟨u,v,w,z,dc,sign,call,(cashStep cash.input).mpr c⟩

end Program.CreateDomainFlow
