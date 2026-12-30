import CreateDomainStore
import CreateLayoutGuard

namespace Program.CreateDomainHost
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance CreateFresh CreateDomainStore

/-! The zero-id instruction creates two clearing-owned records and
one classic token account. The authority is a derived address only. -/

abbrev tag : Bytes := [124,183,101,247,63,234,219,165]
def ix (id : UInt16) := tag ++ encode 2 id.toNat
def domainSeeds (id : UInt16) := [Creation.seed "domain",encode 2 id.toNat]
def authSeeds (id : UInt16) := [Creation.seed "vault_auth",encode 2 id.toNat,Creation.zeros 2]
def vaultSeeds (id : UInt16) (mint : Raw) :=
  [Creation.seed "vault",encode 2 id.toNat,Creation.zeros 2,asBytes mint.account.key]
def cashSeeds (id : UInt16) := [Creation.seed "cash",encode 2 id.toNat,Creation.zeros 2]

def initialized (program : Key) (a : Raw) (data : Bytes) : Raw :=
  {a with account := {a.account with program := program},data := data}

def physical (mint auth : Key) :=
  asBytes mint ++ asBytes auth ++ Creation.zeros 44 ++ [1] ++ Creation.zeros 56

def Token (e : Env) (mint token : Raw) :=
  token.executable ∧ token.account.key = e.runtime.token ∧
    mint.account.program = e.runtime.token ∧ mint.data.length = 82

def Addresses (e : Env) (mint d auth v l : Raw) (id : UInt16) (db ab vb lb : UInt8) :=
  e.derive (domainSeeds id) = some (d.account.key,db) ∧
  e.derive (authSeeds id) = some (auth.account.key,ab) ∧
  e.derive (vaultSeeds id mint) = some (v.account.key,vb) ∧
  e.derive (cashSeeds id) = some (l.account.key,lb)

theorem host (e : Env) (o c mint d auth v l tok y dom vault ledger : Raw) (id : UInt16) :
    Creation.dispatch e (ix id) [o,c,mint,d,auth,v,l,tok,y] =
      some [o,c,mint,dom,auth,vault,ledger,tok,y] ↔
    CreateLayoutGuard.Root e o c ∧ Ready o d y 0 ∧ Ready o v y 0 ∧ Ready o l y 0 ∧
    Token e mint tok ∧ CreateDomainGate.allowed mint ∧ id = 0 ∧
    ∃ db ab vb lb, Addresses e mint d auth v l id db ab vb lb ∧
      dom = initialized e.runtime.clearing d (config mint.account.key v.account.key db vb ab) ∧
      vault = initialized e.runtime.token v (physical mint.account.key auth.account.key) ∧
      ledger = initialized e.runtime.clearing l (cash d.account.key lb) := by
  have header : (ix id).take 8 = tag := rfl
  have n : (ix id).length = 10 := by simp [ix,tag,width]
  have num : Wire.read (ix id) 8 2 = id.toNat := by
    have take : ((ix id).drop 8).take 2 = encode 2 id.toNat := rfl
    rw [Wire.read,take,roundTrip _ _ id.toNat_lt]
  by_cases isZero : id = 0
  · subst id
    have enc : encode 2 0 = Creation.zeros 2 := rfl
    simp [Creation.dispatch,header,n,num,Creation.domainAccounts,guard,Option.bind_eq_some_iff,
      Prod.exists,Creation.init_iff,Ready,tag,Token,CreateDomainGate.allowed,Addresses,domainSeeds,
      authSeeds,vaultSeeds,cashSeeds,initialized,config,physical,cash,CreateLayoutGuard.Root,
      authority,enc]
    constructor
    · rintro ⟨⟨pay,_,root⟩,x,z,k,⟨⟨exe,tid,own,len,allowed⟩,va,vb,vKey,aa,ab,aKey,
        ⟨aEq,vEq,vp,vw,vd,vx⟩,cfg,⟨dp,dw,dx,dd,db,dKey,dc⟩,led,⟨lp,lw,lx,ld,lb,lKey,lc⟩,
        dOut,vOut,lOut⟩,dxEq,vzEq,lkEq⟩
      subst aa va
      exact ⟨root,⟨pay,dw,dp,dd,dx⟩,⟨pay,vw,vp,vd,vx⟩,⟨pay,lw,lp,ld,lx⟩,⟨exe,tid,own,len⟩,
        allowed,db,ab,vb,lb,⟨dKey,aKey,vKey,lKey⟩,(dOut.trans dxEq).symm.trans dc,
        (vOut.trans vzEq).symm,(lOut.trans lkEq).symm.trans lc⟩
    · rintro ⟨root,⟨pay,dw,dp,dd,dx⟩,⟨_,vw,vp,vd,vx⟩,⟨_,lw,lp,ld,lx⟩,⟨exe,tid,own,len⟩,
        allowed,db,ab,vb,lb,⟨dKey,aKey,vKey,lKey⟩,dc,vc,lc⟩
      have signed := pay
      simp only [Creation.payer,Bool.and_eq_true] at signed
      exact ⟨⟨pay,signed.1.1.1,root⟩,dom,vault,ledger,⟨⟨exe,tid,own,len,allowed⟩,_,vb,vKey,_,ab,aKey,
        ⟨rfl,rfl,vp,vw,vd,vx⟩,dom,⟨dp,dw,dx,dd,db,dKey,dc⟩,ledger,⟨lp,lw,lx,ld,lb,lKey,lc⟩,
        rfl,vc.symm,rfl⟩,rfl,rfl,rfl⟩
  · have ne : id.toNat ≠ 0 := fun h => isZero (UInt16.toNat_inj.mp h)
    simp [Creation.dispatch,header,n,num,Creation.domainAccounts,guard,Option.bind_eq_some_iff,
      tag,isZero,ne]

end Program.CreateDomainHost
