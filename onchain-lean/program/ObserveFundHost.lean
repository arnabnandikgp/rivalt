import ObserveFundRecord

namespace Program.ObserveFundHost
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage ObserveTerms CreateFresh

def data (m : Raw) (b : UInt8) (ix : Bytes) (n : UInt64) :=
  ObserveFundRecord.header m b false ++ ix.drop 8 ++ Creation.zeros (88+4*(32-n.toNat))
def change (a : Raw) (e : Env) (ix : Bytes) :=
  {a with data := Wire.put (Wire.put a.data 10 [2]) 205 (encode 8 (deadline e ix))}
def initialized (e : Env) (a : Raw) (xs : Bytes) :=
  {a with account := {a.account with program := e.runtime.clearing},data := xs}

def Approved (e : Env) (o c d m st a f x y : Raw) (ix : Bytes) (n : UInt64) (b k : UInt8) :=
  ObserveAccess.Authorized e o c d m st ∧
  Ready o f y 0 ∧ e.derive (ObserveFundRecord.seeds m false) = some (f.account.key,b) ∧
  Ready o x y 0 ∧ e.derive (ObserveFundRecord.seeds m true) = some (x.account.key,k) ∧
  (Governance.risk e d m a ∧ a.account.writable = true) ∧ eligible e st a ix n

theorem duration (ix : Bytes) : (period ix).toNat = if fast ix == 1 then 60 else 3600 := by
  unfold period
  split <;> rfl

theorem host {ix : Bytes} {n : UInt64} (form : Form ix n) (e : Env) (oracle : Key) (lookup : Derive)
    (o c d m st a f x y snap fund acc : Raw) :
    Observation.dispatch e oracle lookup ix [o,c,d,m,st,a,f,x,y] =
      some ([o,c,d,m,st,snap,fund,acc,y],[]) ↔
    ∃ b k, Approved e o c d m st a f x y ix n b k ∧ snap = change a e ix ∧
      fund = initialized e f (data m b ix n) ∧
      acc = initialized e x (ObserveFundRecord.record m k true) := by
  have count : Wire.read ix 29 4 = n.toNat := form.length
  have fastOk : Wire.read ix 8 1 ≤ 1 := form.compressed
  have time : deadline e ix = Observation.nextTime e.clock.time.toNat
      (if Wire.read ix 8 1 == 1 then 60 else 3600) := by rw [deadline,duration]
  simp only [Approved,ObserveAccess.Authorized,← GovernContract.root_iff]
  simp [Observation.dispatch,form.selector,tag,Observation.initFund,guard,Option.bind_eq_some_iff,
    count,fastOk,form.size,Creation.init_iff,Ready,eligible,ObserveMakers.valid,ObserveMakers.sorted,
    ObserveFundRecord.seeds,time,change,initialized,Prod.exists]
  simp only [data,ObserveFundRecord.record,ObserveFundRecord.header,List.append_assoc]
  constructor
  · rintro ⟨⟨pay,g,dom,mkt,status,r⟩,u,v,z,
      ⟨⟨flag,kind,seq,wr,i,j,l,h,rev,small,big⟩,⟨ord,now,empty⟩,
       _,⟨pf,wf,ef,df,b,kf,hf⟩,_,⟨px,wx,ex,dx,k,kx,hx⟩,bound,s1,f1,x1⟩,s2,f2,x2⟩
    exact ⟨b,k,⟨⟨⟨g,dom⟩,mkt,status⟩,⟨pay,wf,pf,df,ef⟩,kf,⟨pay,wx,px,dx,ex⟩,kx,⟨r,wr⟩,
      flag,kind,seq,⟨i,j,l,h,rev,small,big,ord⟩,now,empty,bound⟩,(s1.trans s2).symm,
      (f1.trans f2).symm.trans hf,(x1.trans x2).symm.trans hx⟩
  · rintro ⟨b,k,⟨⟨⟨g,dom⟩,mkt,status⟩,⟨pay,wf,pf,df,ef⟩,kf,⟨_,wx,px,dx,ex⟩,kx,⟨r,wr⟩,
      flag,kind,seq,⟨i,j,l,h,rev,small,big,ord⟩,now,empty,bound⟩,s1,hf,hx⟩
    exact ⟨⟨pay,g,dom,mkt,status,r⟩,snap,fund,acc,⟨⟨flag,kind,seq,wr,i,j,l,h,rev,small,big⟩,
      ⟨ord,now,empty⟩,fund,⟨pf,wf,ef,df,b,kf,hf⟩,acc,⟨px,wx,ex,dx,k,kx,hx⟩,bound,
      s1.symm,rfl,rfl⟩,rfl,rfl,rfl⟩

end Program.ObserveFundHost
