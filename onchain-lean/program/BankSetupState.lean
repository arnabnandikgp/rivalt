import BankSetupWindow

namespace Program.BankSetupState
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

open ObserveTerms ObserveFundHost
variable {n : Ptr} {ix : Bytes} {b k : UInt8} {e : Env} {r fund prev st : Raw}

structure Initial (e : Env) (ix : Bytes) (n : Ptr) (r fund prev : Raw) : Prop where
  riskSize : r.data.length = 243
  fundSize : fund.data.length = 283
  accSize : prev.data.length = 150
  profile : byte r 10 = 2
  zeroIndex : int r 181 16 = 0
  riskEpoch : word r 197 = 0
  accEpoch : word prev 42 = 0
  window : acc prev = ⟨0,0,0,0,0⟩
  observation : read prev.data 102 48 = 0
  schedule : config fund = Epoch.schedule (fast ix == 1) (read ix 17 2)
  makers : read fund.data 63 4 = n.toNat
  terms : ObserveMakers.valid ix n.toNat
  cap : FundConfig.Valid fund
  clock : 0 ≤ e.clock.time
  stop : int r 205 8 = deadline e ix

theorem initial {o protocol d sys : Raw} {oracle : Key} {lookup : Derive}
    (form : Form ix n) (host : Observation.dispatch e oracle lookup ix [o,protocol,d,m,st,a,f,x,sys] =
      some ([o,protocol,d,m,st,r,fund,prev,sys],[])) :
    Initial e ix n r fund prev := by
  have valid := FundConfig.setup form host
  obtain ⟨b,k,approved,snap,terms,state⟩ := (ObserveFundHost.host form e oracle lookup ..).mp host
  obtain ⟨_,_,_,_,_,⟨risk,_⟩,_,_,_,params,lo,blank,hi⟩ := approved
  have width : a.data.length = 243 := by
    simp only [Governance.risk,Governance.record,RiskWire.schema,Bool.and_eq_true,beq_iff_eq] at risk
    exact risk.1.1.1.1.1.1.1.2
  have lim : n.toNat ≤ 32 := params.2.2.2.2.2.2.1
  subst r fund prev
  obtain ⟨length,profile,index,epoch,time⟩ := BankSetupWindow.snapshot width blank hi rfl
  obtain ⟨seq,accum,hist⟩ := BankSetupWindow.accumulator
    (prev := initialized e x (ObserveFundRecord.record m k true)) (m := m) (k := k) rfl
  exact ⟨length,BankSetupTerms.size form lim m b,ObserveFundRecord.size m k true,profile,
    index,epoch,seq,accum,hist,BankSetupTerms.schedule (m := m) (b := b) form rfl,
    BankSetupTerms.count (m := m) (b := b) form rfl,params,valid,lo,time⟩

end Program.BankSetupState
