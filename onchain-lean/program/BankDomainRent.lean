import BankDomainDecision

namespace Program.BankDomainRent
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankTable BankAuthority BankSetupSpace CreateBank
open BankCreateWire BankCreateExtra BankCreateRoute
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key} {i j : Nat}

open BankSetupLedger CreateDomainHost
variable {o m d a v l sys dout vout lout : Raw} {r : Rent.Schedule}
    {amount : UInt64}

abbrev op : Engine.Entry := BankCreationRent.entry .domain
def report (o c m d a v l tok sys : Raw) : Engine.Report :=
  ⟨true,[o,c,m,d,a,v,l,tok,sys],[],none⟩

def token (r : Rent.Schedule) (e : Env) (o v : Raw) : Rent.Step :=
  ⟨Rent.minimum r 165,⟨0,[o.account.key,v.account.key],
    encode 4 0 ++ encode 8 (Rent.minimum r 165) ++ encode 8 165 ++ asBytes e.runtime.token⟩⟩

def init (e : Env) (m a v : Raw) : Rent.Step :=
  ⟨0,⟨e.runtime.token,[v.account.key,m.account.key],[18] ++ asBytes a.account.key⟩⟩

def bills (r : Rent.Schedule) (e : Env) (o m d a v l : Raw) :=
  [charge r e o d 82,token r e o v,init e m a v,charge r e o l 76]

theorem fields (data : vout.data = physical m.account.key a.account.key) :
    CashWire.key vout 0 = m.account.key ∧ field vout 32 32 = asBytes a.account.key := by
  have size (k : Key) : (asBytes k).length = 32 := Wire.width ..
  have eq : vout.data.take 32 = asBytes m.account.key := by
    rw [data,physical]
    simp only [List.append_assoc]
    exact List.take_left' (size _)
  constructor
  · rw [CashWire.key,Wire.read,List.drop_zero,eq,asBytes,Wire.roundTrip _ _ m.account.key.isLt]
    simp
  · rw [field,data,physical]
    simp only [List.append_assoc,List.drop_left' (size _),List.take_left' (size _)]

variable (profile : Profile r e o amount.toNat) (dom : Target r o d sys 82)
    (vault : Target r o v sys 165) (cash : Target r o l sys 76)
include profile dom vault cash

theorem plan (c m a tok : Raw) (x₁ x₂ x₄ x₇ x₈ : UInt64) :
    Rent.steps r e.runtime op [o,c,m,d,a,v,l,tok,sys]
      [amount.toNat,x₁.toNat,x₂.toNat,0,x₄.toNat,0,0,x₇.toNat,x₈.toNat] =
      some (bills r e o m d a v l) := by
  obtain ⟨payer,wd,pd,_,dd,ed⟩ := dom.ready
  obtain ⟨_,wv,pv,_,dv,ev⟩ := vault.ready
  obtain ⟨_,wl,pl,_,dl,el⟩ := cash.ready
  simp [Creation.payer] at payer
  simp [op,BankCreationRent.entry,BankCreateWire.word,Rent.steps,Rent.allocations,bills,
    charge,token,init,List.mapM_cons,payer.1.1.1,payer.1.1.2,profile.payer,profile.ordinary,
    profile.empty,dom.distinct,wd,pd,dd,ed,dom.price,dom.bounded,
    vault.distinct,wv,pv,dv,ev,vault.price,vault.bounded,
    cash.distinct,wl,pl,dl,el,cash.price,cash.bounded,guard]

variable (c tok : Raw) (x₁ x₂ x₄ x₇ x₈ : UInt64)
    (classic : e.runtime.token = CreateDomainToken.classic)
    (dx : dout.data.length = 82) (dk : dout.account.key = d.account.key)
    (dp : dout.account.program = e.runtime.clearing)
    (vx : vout.data.length = 165) (vk : vout.account.key = v.account.key)
    (vp : vout.account.program = e.runtime.token)
    (data : vout.data = physical m.account.key a.account.key)
    (lx : lout.data.length = 76) (lk : lout.account.key = l.account.key)
    (lp : lout.account.program = e.runtime.clearing)
    (paid : Rent.minimum r 82 + Rent.minimum r 165 + Rent.minimum r 76 ≤ amount.toNat)
include c tok x₁ x₂ x₄ x₇ x₈ classic dx dk dp vx vk vp data lx lk lp paid

theorem settled :
    Rent.settle r e.runtime [o,c,m,d,a,v,l,tok,sys]
      [o,c,m,dout,a,vout,lout,tok,sys]
      [amount.toNat,x₁.toNat,x₂.toNat,0,x₄.toNat,0,0,x₇.toNat,x₈.toNat] =
      some ([amount.toNat-(Rent.minimum r 82+Rent.minimum r 165+Rent.minimum r 76),
        x₁.toNat,x₂.toNat,Rent.minimum r 82,x₄.toNat,Rent.minimum r 165,Rent.minimum r 76,x₇.toNat,x₈.toNat],
        (bills r e o m d a v l).map Rent.Step.call) := by
  obtain ⟨payer,wd,pd,_,dd,ed⟩ := dom.ready
  obtain ⟨_,wv,pv,_,dv,ev⟩ := vault.ready
  obtain ⟨_,wl,pl,_,dl,el⟩ := cash.ready
  simp [Creation.payer] at payer
  have fits (v : UInt64) : v.toNat < 18446744073709551616 := v.toNat_lt
  have distinct : (0#256) ≠ e.runtime.token := by rw [classic];decide
  have enough := paid
  rw [Nat.add_assoc] at enough
  simp [Rent.settle,Rent.collect,Rent.charge,Rent.create,Rent.initToken,bills,charge,token,init,
    (fields data).1,(fields data).2,guard,dx,dk,dp,vx,vk,vp,lx,lk,lp,Nat.add_assoc,enough,
    show (0#256) ≠ e.runtime.clearing from profile.clearing.symm,profile.token,distinct,fits,
    dom.distinct,wd,pd,dd,ed,dom.price,dom.bounded,
    vault.distinct,wv,pv,dv,ev,vault.price,vault.bounded,
    cash.distinct,wl,pl,dl,el,cash.price,cash.bounded,
    profile.payer,profile.empty,profile.ordinary,payer.1.1.1,payer.1.1.2]

theorem final :
    let old := [o,c,m,d,a,v,l,tok,sys]
    let prior := [amount.toNat,x₁.toNat,x₂.toNat,0,x₄.toNat,0,0,x₇.toNat,x₈.toNat]
    let steps := bills r e o m d a v l
    let calls := steps.map Rent.Step.call
    let done := report o c m dout a vout lout tok sys
    let payment := Rent.minimum r 82 + Rent.minimum r 165 + Rent.minimum r 76
    let next := [amount.toNat-payment,x₁.toNat,x₂.toNat,Rent.minimum r 82,x₄.toNat,
      Rent.minimum r 165,Rent.minimum r 76,x₇.toNat,x₈.toNat]
    Rent.finalize r e.runtime old prior steps done =
      some (if Residual r amount.toNat payment then ⟨done,next,calls,calls⟩
        else ⟨Engine.stop old,prior,[],calls⟩) := by
  have result := settled profile dom vault cash c tok x₁ x₂ x₄ x₇ x₈ classic
    dx dk dp vx vk vp data lx lk lp paid
  have sum : ((bills r e o m d a v l).map Rent.Step.cost).sum =
      Rent.minimum r 82 + Rent.minimum r 165 + Rent.minimum r 76 := by
    simp [bills,token,init,charge,Nat.add_assoc]
  have pos : 0 < Rent.minimum r 82 + Rent.minimum r 165 + Rent.minimum r 76 :=
    Nat.add_pos_left (Nat.add_pos_left dom.price _) _
  rw [← sum] at result paid pos
  dsimp only
  rw [← sum]
  exact BankSetupLedger.success (ss := bills r e o m d a v l)
    (report := report o c m dout a vout lout tok sys) rfl pos paid result

end Program.BankDomainRent
