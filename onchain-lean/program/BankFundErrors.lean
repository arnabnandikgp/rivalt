import BankFundFinal

namespace Program.BankFundErrors
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankTable BankAuthority BankObserved Governance GovernInput GovernCheck
variable {xs : List SerializedAccSpec} {e : Env} {i j n used : Nat} {code : Ptr}
open BankWire BankSetupWire BankSetupTable BankSetupMap ObserveFundBank
variable {v w z : SvmState} {acc : Bool} {b : UInt8} {k q d m g pid : Ptr} {keys : Nat → Key}
open BankFundScope BankFundRequired
variable {num : Ptr} {bs : Bytes} {a : Raw}
open ObserveFundRoute BankSetupSpace

open BankFundService
open BankFundLinked ObserveFundHost
variable {oracle : Key} {lookup : Derive}
open CreateBank BankFundDecision
variable {post : SvmState} {x y r : Raw} {ys zs : Bytes}
open ObserveTerms BankActivationResult
variable {sp ap msg fp : Ptr} {ix : Bytes} {st : Raw}

local instance (ix : Bytes) (n : Nat) : Decidable (ObserveMakers.valid ix n) := by
  unfold ObserveMakers.valid ObserveMakers.sorted
  infer_instance

def expected (e : Env) (st a : Raw) (ix : Bytes) (num : Ptr) : Option Ptr :=
  if byte st 50 = 0 then
    if byte a 10 = 1 ∧ word a 230 = 0 then
      if ObserveMakers.valid ix num.toNat then
        if 0 ≤ e.clock.time ∧ Wire.read a.data 181 24 = 0 then
          if deadline e ix < 2^63 then none else some 6010
        else some 6031
      else some 6029
    else some 6004
  else some 6007

theorem params (form : Form ix num) (im : BytesAt s msg ix) (bad : ¬ ObserveMakers.valid ix num.toNat) :
    Observe.params msg num s = .err 6029 s := by
  have no : Observe.params msg num s ≠ .ok () s :=
    fun yes => bad ((ObserveMakers.params_iff im num form.size s).mp yes).1
  rw [ObserveMakers.params] at no ⊢
  unfold ObserveMakers.test at no ⊢
  split
  · next yes => exact (no (ite_eq_left yes)).elim
  · rfl

theorem early (h : Inputs s sp ap msg num e st a ix)
    (bad : ¬ (byte st 50 = 0 ∧ byte a 10 = 1 ∧ word a 230 = 0 ∧ ObserveMakers.valid ix num.toNat)) :
    ∃ c, expected e st a ix num = some c ∧ ObserveTerms.before sp ap msg num s = .err c s := by
  have flag : s.readU8 (sp+50) = byte st 50 := AccountImage.asByte h.state 50 (by have := h.ss;omega)
  have profile : s.readU8 (ap+10) = byte a 10 := AccountImage.asByte h.risk 10 (by have := h.sz;omega)
  have seq : s.readU64 (ap+230) = word a 230 := OwnerRead.wordAt h.risk 230 (by have := h.sz;omega)
  simp only [expected,ObserveTerms.before,Bind.bind,SolanaM.bind,loadU8,rawLoadU8,loadU64,rawLoadU64,flag,
    SolanaM.require,beq_iff_eq,Bool.and_eq_true]
  split
  · next ok =>
    simp only [SolanaM.pure,profile,seq]
    split
    · next init =>
      have no : ¬ ObserveMakers.valid ix num.toNat := fun y => bad ⟨ok,init.1,init.2,y⟩
      simp only [no,ite_false,SolanaM.pure]
      exact ⟨6029,rfl,params h.form h.bytes no⟩
    · exact ⟨6004,rfl,rfl⟩
  · exact ⟨6007,rfl,rfl⟩

theorem late (form : Form ix num) (bytes : BytesAt s msg ix) (risk : BytesAt s ap a.data)
    (sz : a.data.length = 243) (now : UInt64) (clock : now.toBitVec.toInt = e.clock.time)
    (bad : ¬ (0 ≤ e.clock.time ∧ Wire.read a.data 181 24 = 0 ∧ deadline e ix < 2^63)) :
    ObserveTerms.after ap msg now s =
      .err (if 0 ≤ e.clock.time ∧ Wire.read a.data 181 24 = 0 then 6010 else 6031) s := by
  have lo : (s.readU64 (ap+181)).toNat = Wire.read a.data 181 8 := read64 risk 181 (by omega)
  have hi : (s.readU64 (ap+189)).toNat = Wire.read a.data 189 8 := read64 risk 189 (by omega)
  have epoch : (s.readU64 (ap+197)).toNat = Wire.read a.data 197 8 := read64 risk 197 (by omega)
  have blank : (s.readU64 (ap+181) = 0 ∧ s.readU64 (ap+189) = 0 ∧ s.readU64 (ap+197) = 0) ↔
      Wire.read a.data 181 24 = 0 := by
    rw [ObserveTerms.empty,← lo,← hi,← epoch]
    simp only [← UInt64.toNat_inj,UInt64.toNat_zero]
  have flag := compressed form bytes
  have periodEq : (if s.readU8 (msg+8) == 1 then (60:UInt64) else 3600) = period ix := by
    simp only [period,← flag,beq_iff_eq,← UInt8.toNat_inj,UInt8.toNat_one]
  have valid : period ix = 60 ∨ period ix = 3600 := by unfold period;split <;> simp
  have pos : now < 0x8000000000000000 ↔ 0 ≤ e.clock.time := by
    rw [← clock,UInt64.lt_iff_toNat_lt,BitVec.toInt_eq_toNat_cond,UInt64.toNat_toBitVec]
    have := now.toNat_lt
    change now.toNat < 2^63 ↔ _
    omega
  simp only [ObserveTerms.after,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,loadU8,rawLoadU8,SolanaM.require,
    Bool.and_eq_true,decide_eq_true_eq,beq_iff_eq,and_assoc,blank,pos]
  by_cases good : 0 ≤ e.clock.time ∧ Wire.read a.data 181 24 = 0
  · rw [ite_eq_left good,ite_eq_left good]
    simp only [SolanaM.pure]
    simp only [beq_iff_eq] at periodEq
    rw [periodEq]
    have bound : now.toNat < 2^63 := UInt64.lt_iff_toNat_lt.mp (pos.mpr good.1)
    have val : e.clock.time.toNat = now.toNat := by
      rw [← clock,BitVec.toInt_eq_toNat_cond,UInt64.toNat_toBitVec];omega
    have overflow : ¬ deadline e ix < 2^63 := fun le => bad ⟨good.1,good.2,le⟩
    rw [deadline,val] at overflow
    rw [ObserveProof.boundary s now _ bound valid]
    exact ite_eq_right overflow
  · rw [ite_eq_right good,ite_eq_right good]
    rfl

theorem rejected (h : Inputs s sp ap msg num e st a ix) (bad : ¬ eligible e st a ix num) :
    ∃ c v, expected e st a ix num = some c ∧ validate sp ap msg num s = .err c v := by
  by_cases front : byte st 50 = 0 ∧ byte a 10 = 1 ∧ word a 230 = 0 ∧ ObserveMakers.valid ix num.toNat
  · have step := (ObserveTerms.first h.form h.bytes h.state h.risk h.ss h.sz s).mpr ⟨front,rfl⟩
    obtain ⟨clk,fr⟩ := ObserveRisk.time h.clock
    obtain ⟨inactive,kind,seq,valid⟩ := front
    have no : ¬ (0 ≤ e.clock.time ∧ Wire.read a.data 181 24 = 0 ∧ deadline e ix < 2^63) :=
      fun yes => bad ⟨inactive,kind,seq,valid,yes⟩
    have err := late h.form (OwnerScratch.keepInput h.bytes h.ixAbove (below fr))
      (OwnerScratch.keepInput h.risk h.above (below fr)) h.sz _ h.clock.time no
    refine ⟨_,_,?_,by simp only [validate,Bind.bind,SolanaM.bind,step,clk];exact err⟩
    rw [expected,ite_eq_left inactive,ite_eq_left ⟨kind,seq⟩,ite_eq_left valid]
    split
    · next yes => rw [ite_eq_right (show ¬ deadline e ix < 2^63 from fun lt => no ⟨yes.1,yes.2,lt⟩)]
    · rfl
  · obtain ⟨c,eq,err⟩ := early h front
    exact ⟨c,s,eq,by simp only [validate,Bind.bind,SolanaM.bind,err]⟩

theorem accepted (ok : eligible e st a ix num) : expected e st a ix num = none := by
  obtain ⟨inactive,kind,seq,valid,time,empty,lt⟩ := ok
  rw [expected,ite_eq_left inactive,ite_eq_left ⟨kind,seq⟩,ite_eq_left valid,
    ite_eq_left ⟨time,empty⟩,ite_eq_left lt]

end Program.BankFundErrors
