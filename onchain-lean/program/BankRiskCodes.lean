import BankRiskFinal

namespace Program.BankRiskCodes
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankTable BankAuthority BankObserved Governance GovernInput GovernCheck
variable {xs : List SerializedAccSpec} {e : Env} {i j n used : Nat} {code : Ptr}
open BankWire BankSetupWire BankSetupTable ObserveRiskRoute BankSetupRisk
open CreateBank BankRiskBank
variable {keys : Nat → Key} {oracle : Key} {lookup : Derive}
open BankRiskDecision BankRiskResult
open ObserveRisk BankActivationResult
variable {m st : Raw} {limit : UInt16} {pm ps : Ptr}

def expected (e : Env) (m st : Raw) (limit : UInt16) : Option Ptr :=
  if byte st 50 = 0 ∧ key m 47 ≠ 0 ∧ limit.toNat < 10000 then
    if 0 ≤ e.clock.time then
      if deadline e < 2^63 then none else some 6010
    else some 6018
  else some 6007

theorem bad (h : Clock s e) (market : BytesAt s pm m.data) (state : BytesAt s ps st.data)
    (ms : m.data.length = 83) (ss : st.data.length = 51)
    (no : ¬ eligible e m st limit) :
    ∃ c w, expected e m st limit = some c ∧ validate pm ps limit s = .err c w := by
  have nz : Create.nonzero (pm+47) s = .ok (decide (key m 47 ≠ 0)) s :=
    CreateSignStore.nonzero (AccountImage.asKey market 47 (by omega))
  have flag : s.readU8 (ps+50) = byte st 50 := AccountImage.asByte state 50 (by omega)
  have test : ((byte st 50 == 0 && decide (key m 47 ≠ 0) && decide (limit < 10000)) = true) ↔
      byte st 50 = 0 ∧ key m 47 ≠ 0 ∧ limit.toNat < 10000 := by
    simp only [Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,UInt16.lt_iff_toNat_lt,and_assoc];rfl
  unfold expected
  split
  · next valid =>
    have good : ObserveRisk.check pm ps limit s = .ok () s := by
      simp only [ObserveRisk.check,Bind.bind,SolanaM.bind,loadU8,rawLoadU8,flag,nz,test.mpr valid]
      rfl
    have clk := (time h).1
    have lt : s.unixTimestamp < 0x8000000000000000 ↔ 0 ≤ e.clock.time := by
      rw [← h.time,UInt64.lt_iff_toNat_lt,BitVec.toInt_eq_toNat_cond,UInt64.toNat_toBitVec]
      have := s.unixTimestamp.toNat_lt
      change s.unixTimestamp.toNat < 2^63 ↔ _
      omega
    split
    · next pos =>
      have range : s.unixTimestamp.toNat < 2^63 := UInt64.lt_iff_toNat_lt.mp (lt.mpr pos)
      have stampEq : e.clock.time.toNat = s.unixTimestamp.toNat := by
        rw [← h.time,BitVec.toInt_eq_toNat_cond,UInt64.toNat_toBitVec];omega
      have late : ¬ deadline e < 2^63 := fun ok =>
        no ⟨valid.1,valid.2.1,valid.2.2,pos,ok⟩
      rw [ite_eq_right late]
      have boundary := ObserveProof.boundary (OwnerClock.stamp s) s.unixTimestamp 3600 range (.inr rfl)
      unfold deadline at late
      rw [stampEq] at late
      change Observe.boundary _ _ _ = (if Observation.nextTime _ 3600 < 2^63 then _ else _) at boundary
      rw [ite_eq_right late] at boundary
      refine ⟨6010,OwnerClock.stamp s,rfl,?_⟩
      simp only [validate,Bind.bind,SolanaM.bind,good,clk,decide_eq_true (lt.mpr pos),
        SolanaM.require,ite_true,SolanaM.pure,boundary]
    · next neg =>
      refine ⟨6018,OwnerClock.stamp s,rfl,?_⟩
      simp only [validate,Bind.bind,SolanaM.bind,good,clk,decide_eq_false (mt lt.mp neg)]
      rfl
  · next fail =>
    refine ⟨6007,s,rfl,?_⟩
    simp only [validate,ObserveRisk.check,Bind.bind,SolanaM.bind,loadU8,rawLoadU8,flag,nz,
      SolanaM.require,test,fail,ite_false,SolanaM.fail]

theorem classification (h : BankRiskBank.Runtime s p xs len e keys)
    (sel : (message s p xs len).take 8 = riskTag)
    (body : Layout xs (receiver s p xs len) len)
    (authOk : ObserveAccess.Authorized e (row s p xs 0) (row s p xs 1) (row s p xs 2)
      (row s p xs 3) (row s p xs 4))
    (ready : BankCreateAttempt.Addressed e (row s p xs 0) (row s p xs 5) (row s p xs 6)
      (seeds (row s p xs 2) (row s p xs 3)))
    (paid : cost s 243 ≤ (descriptor xs 0).lamports.toNat) :
    outcome (ObserveSetup.entry p s) = expected e (row s p xs 3) (row s p xs 4) (cap s p xs len) := by
  have link := BankRiskBank.link h body sel
  obtain ⟨u,yes⟩ := (ObserveAccess.authorized link.admin 6004).iff.mpr authOk
  have tab := (context h body).table
  have cash : funds s (slots p xs len).g = (descriptor xs 0).lamports.toNat :=
    congrArg UInt64.toNat (slot tab (i := 0) (by have := body.count;omega)).balance
  obtain ⟨b,w,op⟩ := (BankRiskPrefix.permitted link yes).mpr ⟨ready,by rw [cash];exact paid⟩
  obtain ⟨step,alloc⟩ := BankRiskPrefix.openedCall link yes op
  have view := link.reads u b w yes op
  obtain ⟨ms,ss⟩ := ObserveRiskEntry.sizes link yes
  rw [step]
  by_cases valid : eligible e (row s p xs 3) (row s p xs 4) (cap s p xs len)
  · obtain ⟨_,ok,_⟩ := (ObserveRiskFinish.finished view ms ss alloc.zero _ b).2 valid
    rw [ok]
    obtain ⟨status,src,conf,now,endAt⟩ := valid
    rw [expected,ite_eq_left ⟨status,src,conf⟩,ite_eq_left now,ite_eq_left endAt]
    rfl
  · obtain ⟨c,v,eq,err⟩ := bad view.clock view.terms view.state ms ss valid
    rw [eq,finish]
    simp only [Bind.bind,SolanaM.bind,err,outcome]

end Program.BankRiskCodes
