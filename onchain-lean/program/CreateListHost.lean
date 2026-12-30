import CreateListStore

namespace Program.CreateListHost
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance CreateFresh CreateListGate CreateListStore

/-! The market and its state use distinct seeds and addresses.
The domain advances once even though there are two System calls. -/

abbrev tag : Bytes := [161,93,3,53,190,113,67,32]
def ix (id : UInt32) (cross : UInt8) : Bytes := tag ++ payload id cross
def marketSeeds (id : UInt32) := [Creation.seed "market",encode 4 id.toNat]
def stateSeeds (id : UInt32) := [Creation.seed "mstate",encode 4 id.toNat]
def initialized (e : Env) (a : Raw) (data : Bytes) : Raw :=
  {a with account := {a.account with program := e.runtime.clearing},data := data}

theorem host (e : Env) (o c d m st y dom out state : Raw) (id : UInt32) (cross : UInt8) :
    Creation.dispatch e (ix id cross) [o,c,d,m,st,y] = some [o,c,dom,out,state,y] ↔
      GovernContract.Root e o c d ∧ d.account.writable ∧ Ready o m y 0 ∧ Ready o st y 0 ∧
      valid d id cross ∧ id.toNat + 1 < 2^32 ∧ dom = change d id ∧
      ∃ mb sb, e.derive (marketSeeds id) = some (m.account.key,mb) ∧
        e.derive (stateSeeds id) = some (st.account.key,sb) ∧
        out = initialized e m (marketData d.account.key id cross mb) ∧
        state = initialized e st (stateData m.account.key sb) := by
  have header : (ix id cross).take 8 = tag := rfl
  have n : (ix id cross).length = 13 := by simp [ix,tag,payload,width]
  have code : UInt32.ofNat (Wire.read (ix id cross) 8 4) = id := by
    have take : ((ix id cross).drop 8).take 4 = encode 4 id.toNat := rfl
    rw [Wire.read,take,roundTrip _ _ id.toNat_lt,UInt32.ofNat_toNat]
  have flag : UInt8.ofNat (Wire.read (ix id cross) 12 1) = cross := by
    have take : ((ix id cross).drop 12).take 1 = [cross] := rfl
    simp [Wire.read,take,decode]
  rw [← GovernContract.root_iff]
  simp [Creation.dispatch,header,n,code,flag,Creation.list,guard,Option.bind_eq_some_iff,
    Creation.init_iff,Ready,tag,valid,change,initialized,marketSeeds,stateSeeds,marketData,stateData]
  constructor
  · rintro ⟨⟨pay,auth,domain⟩,a,k,z,⟨⟨wr,code,flag,fit⟩,u,⟨pm,wm,xm,dm,bm,hm,um⟩,v,
      ⟨ps,ws,xs,ds,bs,hs,vs⟩,domEq,first,last⟩,dEq,mEq,sEq⟩
    exact ⟨⟨auth,domain⟩,wr,⟨pay,wm,pm,dm,xm⟩,⟨pay,ws,ps,ds,xs⟩,⟨code,flag⟩,
      Nat.succ_lt_succ fit,(domEq.trans dEq).symm,bm,hm,bs,hs,
      (first.trans mEq).symm.trans um,(last.trans sEq).symm.trans vs⟩
  · rintro ⟨⟨auth,domain⟩,wr,⟨pay,wm,pm,dm,xm⟩,⟨_,ws,ps,ds,xs⟩,⟨code,flag⟩,fit,dEq,
      bm,hm,bs,hs,mEq,sEq⟩
    exact ⟨⟨pay,auth,domain⟩,dom,out,state,⟨⟨wr,code,flag,Nat.lt_of_succ_lt_succ fit⟩,out,
      ⟨pm,wm,xm,dm,bm,hm,mEq⟩,state,⟨ps,ws,xs,ds,bs,hs,sEq⟩,dEq.symm,rfl,rfl⟩,rfl,rfl,rfl⟩

end Program.CreateListHost
