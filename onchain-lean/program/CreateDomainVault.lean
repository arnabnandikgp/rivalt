import CreateDomainLookup

namespace Program.CreateDomainVault
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance CreateBank CreateDomainHost CreateDomainLookup

/-! The System allocation uses the token owner pointer. Only after that
call does InitializeAccount3 set the vault's mint, authority and state.
Completion of the token call is required only for an eligible mint. -/

def initCall (tok vault mint auth : Ptr) :=
  CPI.tokenInitializeAccount3 tok vault mint (AccountView.keyPtr auth)

def opened (s w : SvmState) (g mint vault tok sys pid msg : Ptr) (b : UInt8) :=
  ∃ u, Create.find vault pid (buf s) 4 (vaultArgs s mint msg) = .ok b u ∧
    Create.invoke g vault sys (AccountView.keyPtr tok) 165 (buf s) u = .ok () w

structure Installed (w : SvmState) (vault : Ptr) (e : Env) (m a : Raw) : Prop where
  data : OwnerImage.BytesAt w (AccountView.dataPtr vault) (physical m.account.key a.account.key)
  owner : Address.Stored w (AccountView.ownerPtr vault) e.runtime.token
  size : w.readU64 (vault+ABI.accDataLenOffset) = 165

structure View (s : SvmState) (g mint auth vault tok sys pid msg : Ptr)
    (e : Env) (o m a v k y : Raw) (id : UInt16) : Prop where
  fresh : CreateFresh.Linked s g vault sys o v y 0
  token : CreateDomainToken.Image s mint tok e m k
  lookup : Lookup (vaultArgs s mint msg) vault pid (buf s) 4 e v (vaultSeeds id m)
  bank : CreateFresh.Ready o v y 0 → CreateDomainHost.Token e m k →
    ∀ b u, Create.find vault pid (buf s) 4 (vaultArgs s mint msg) = .ok b u →
    u.rent = s.rent ∧
    Bank u g vault sys (AccountView.keyPtr tok) 165 (buf s) o.account.key e.runtime.token (funds s g)
  available : CreateFresh.Ready o v y 0 → CreateDomainHost.Token e m k → CreateDomainGate.allowed m →
    ∀ b w, opened s w g mint vault tok sys pid msg b →
    ∃ t, initCall tok vault mint auth w = .ok () t
  installed : ∀ b w t, opened s w g mint vault tok sys pid msg b →
    initCall tok vault mint auth w = .ok () t →
    Installed t vault e m a ∧ funds t g = funds w g ∧ funds t vault = funds w vault

variable {s t : SvmState} {g mint auth vault tok sys pid msg : Ptr}
    {e : Env} {o m a v k y : Raw} {id : UInt16} {b : UInt8}

theorem run (h : View s g mint auth vault tok sys pid msg e o m a v k y id) :
    Create.vaultAccount g mint auth vault tok sys pid msg s = .ok b t ↔
    CreateFresh.Ready o v y 0 ∧ CreateDomainHost.Token e m k ∧
    ∃ w, opened s w g mint vault tok sys pid msg b ∧ initCall tok vault mint auth w = .ok () t := by
  have step : Create.vaultAccount g mint auth vault tok sys pid msg =
      (do
        Create.fresh g vault sys
        CreateDomainToken.check mint tok
        fun u => (do
          let bump ← Create.find vault pid (buf u) 4
          Create.invoke g vault sys (AccountView.keyPtr tok) 165 (buf u)
          initCall tok vault mint auth
          return bump : SolanaM UInt8) (vaultArgs u mint msg) : SolanaM UInt8) := by
    simp only [CreateDomainToken.check,GovernRole.assoc]
    rfl
  rw [step,bind_ok_iff,OwnerContext.one]
  conv =>
    lhs
    simp only [CreateFresh.fresh h.fresh,and_assoc,exists_and_left,exists_eq_left]
    simp only [bind_ok_iff,OwnerContext.one,CreateDomainToken.checked h.token,
      and_assoc,exists_and_left,exists_eq_left,pure_ok_iff]
  constructor
  · rintro ⟨ready,token,x,u,find,w,call,z,init,rfl,rfl⟩
    exact ⟨ready,token,w,⟨_,find,call⟩,init⟩
  · rintro ⟨ready,token,w,⟨u,find,call⟩,init⟩
    exact ⟨ready,token,_,_,find,_,call,_,init,rfl,rfl⟩

theorem committed (h : View s g mint auth vault tok sys pid msg e o m a v k y id)
    (ok : Create.vaultAccount g mint auth vault tok sys pid msg s = .ok b t) :
    CreateFresh.Ready o v y 0 ∧ CreateDomainHost.Token e m k ∧
    e.derive (vaultSeeds id m) = some (v.account.key,b) ∧ cost s 165 ≤ funds s g ∧
    funds t g = funds s g - cost s 165 ∧ funds t vault = cost s 165 ∧
    Installed t vault e m a ∧ ∃ w, opened s w g mint vault tok sys pid msg b ∧
      initCall tok vault mint auth w = .ok () t ∧
      Allocated w g vault (AccountView.keyPtr tok) 165 o.account.key e.runtime.token (funds s g) (cost s 165) := by
  obtain ⟨ready,token,w,op,init⟩ := (run h).mp ok
  obtain ⟨u,find,invoke⟩ := op
  obtain ⟨rent,bank⟩ := h.bank ready token b u find
  obtain ⟨enough,alloc⟩ := created bank invoke
  have price : cost u 165 = cost s 165 := by unfold cost;rw [rent]
  rw [price] at enough alloc
  obtain ⟨image,deb,cred⟩ := h.installed b w t ⟨u,find,invoke⟩ init
  exact ⟨ready,token,(address h.lookup b).mp ⟨u,find⟩,enough,deb.trans alloc.debit,
    cred.trans alloc.credit,image,w,⟨u,find,invoke⟩,init,alloc⟩

theorem accepted (h : View s g mint auth vault tok sys pid msg e o m a v k y id)
    (ready : CreateFresh.Ready o v y 0) (token : CreateDomainHost.Token e m k)
    (allowed : CreateDomainGate.allowed m)
    (key : e.derive (vaultSeeds id m) = some (v.account.key,b)) (budget : cost s 165 ≤ funds s g) :
    ∃ t, Create.vaultAccount g mint auth vault tok sys pid msg s = .ok b t := by
  obtain ⟨u,find⟩ := (address h.lookup b).mpr key
  obtain ⟨rent,bank⟩ := h.bank ready token b u find
  have price : cost u 165 = cost s 165 := by unfold cost;rw [rent]
  obtain ⟨w,invoke⟩ := (funded bank).mpr (by rw [price];exact budget)
  have op : opened s w g mint vault tok sys pid msg b := ⟨u,find,invoke⟩
  obtain ⟨z,init⟩ := h.available ready token allowed b w op
  exact ⟨z,(run h).mpr ⟨ready,token,w,op,init⟩⟩

end Program.CreateDomainVault
