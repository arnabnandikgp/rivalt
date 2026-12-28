import ObserveMakers
import ObserveRisk

namespace Program.ObserveTerms
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerClock

abbrev tag : Bytes := [242,17,236,72,101,254,45,232]
abbrev count (ix : Bytes) := Wire.read ix 29 4
abbrev fast (ix : Bytes) := Wire.read ix 8 1
def period (ix : Bytes) : UInt64 := if fast ix == 1 then 60 else 3600
def deadline (e : Env) (ix : Bytes) := Observation.nextTime e.clock.time.toNat (period ix).toNat

structure Form (ix : Bytes) (n : UInt64) : Prop where
  selector : ix.take 8 = tag
  size : ix.length = 33+4*n.toNat
  length : count ix = n.toNat
  compressed : fast ix ≤ 1

def eligible (e : Env) (st a : Raw) (ix : Bytes) (n : UInt64) :=
  byte st 50 = 0 ∧ byte a 10 = 1 ∧ word a 230 = 0 ∧ ObserveMakers.valid ix n.toNat ∧
  0 ≤ e.clock.time ∧ Wire.read a.data 181 24 = 0 ∧ deadline e ix < 2^63

theorem zero (xs ys : Bytes) :
    decode (xs ++ ys) = 0 ↔ decode xs = 0 ∧ decode ys = 0 := by
  induction xs with
  | nil => simp [decode]
  | cons x xs ih =>
    simp only [List.cons_append,decode,Nat.add_eq_zero_iff,Nat.mul_eq_zero,
      show ¬ 256 = 0 by decide,false_or,ih,and_assoc]

theorem empty (data : Bytes) :
    Wire.read data 181 24 = 0 ↔
      Wire.read data 181 8 = 0 ∧ Wire.read data 189 8 = 0 ∧ Wire.read data 197 8 = 0 := by
  simp only [Wire.read]
  rw [show 24 = 8+(8+8) by rfl,List.take_add,zero,List.drop_drop,
    List.take_add (i := 8) (j := 8) (l := data.drop (181+8)),zero,List.drop_drop]

theorem compressed {s : SvmState} {p n : Ptr} {ix : Bytes} (form : Form ix n)
    (im : BytesAt s p ix) :
    (s.readU8 (p+8)).toNat = fast ix := by
  have len := form.size
  have code := im.data 8 (by omega)
  have h8 : 8 < ix.length := by omega
  have eq : ((ix.drop 8).take 1) = [ix[8]] := by
    apply List.ext_getElem (by simp [List.length_take];omega)
    intro j h _
    have z : j = 0 := by simp at h;omega
    subst j
    simp
  rw [fast,Wire.read,eq]
  change (s.mem (p+UInt64.ofNat 8)).toNat = _
  rw [code]
  simp [decode]

def before (st a ix n : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU8 st 50) == 0) 6007
  SolanaM.require ((← loadU8 a 10) == 1 && (← loadU64 a 230) == 0) 6004
  Observe.params ix n

theorem first {s : SvmState} {sp ap msg n : Ptr} {ix : Bytes} {st a : Raw}
    (form : Form ix n) (bytes : BytesAt s msg ix)
    (state : BytesAt s sp st.data) (risk : BytesAt s ap a.data)
    (ss : st.data.length = 51) (sz : a.data.length = 243) (t : SvmState) :
    before sp ap msg n s = .ok () t ↔
    (byte st 50 = 0 ∧ byte a 10 = 1 ∧ word a 230 = 0 ∧ ObserveMakers.valid ix n.toNat) ∧
    t = s := by
  have flag : s.readU8 (sp+50) = byte st 50 := AccountImage.asByte state 50 (by omega)
  have profile : s.readU8 (ap+10) = byte a 10 := AccountImage.asByte risk 10 (by omega)
  have seq : s.readU64 (ap+230) = word a 230 := OwnerRead.wordAt risk 230 (by omega)
  simp only [before,Bind.bind,SolanaM.bind,loadU8,rawLoadU8,loadU64,rawLoadU64,flag,
    SolanaM.require,beq_iff_eq,Bool.and_eq_true]
  by_cases status : byte st 50 = 0
  · rw [ite_eq_left status]
    simp only [SolanaM.pure,profile,seq]
    by_cases initial : byte a 10 = 1 ∧ word a 230 = 0
    · rw [ite_eq_left initial]
      simp only [SolanaM.pure]
      simpa only [status,initial.1,initial.2,true_and] using ObserveMakers.params_iff bytes n form.size t
    · rw [ite_eq_right initial]
      simp [SolanaM.fail,and_assoc] at initial ⊢
      grind
  · rw [ite_eq_right status]
    simp [SolanaM.fail,status]

def after (a ix now : Ptr) : SolanaM UInt64 := do
  SolanaM.require (now < 0x8000000000000000 && (← loadU64 a 181) == 0 &&
    (← loadU64 a 189) == 0 && (← loadU64 a 197) == 0) 6031
  let short ← loadU8 ix 8
  Observe.boundary now (if short == 1 then 60 else 3600)

theorem last {s : SvmState} {ap msg n : Ptr} {ix : Bytes} {a : Raw} {e : Env}
    (form : Form ix n) (bytes : BytesAt s msg ix) (risk : BytesAt s ap a.data)
    (sz : a.data.length = 243) (now : UInt64) (clock : now.toBitVec.toInt = e.clock.time)
    (k : UInt64) (t : SvmState) :
    after ap msg now s = .ok k t ↔
    (0 ≤ e.clock.time ∧ Wire.read a.data 181 24 = 0 ∧ deadline e ix < 2^63) ∧
    k = UInt64.ofNat (deadline e ix) ∧ t = s := by
  have lo : (s.readU64 (ap+181)).toNat = Wire.read a.data 181 8 := read64 risk 181 (by omega)
  have hi : (s.readU64 (ap+189)).toNat = Wire.read a.data 189 8 := read64 risk 189 (by omega)
  have epoch : (s.readU64 (ap+197)).toNat = Wire.read a.data 197 8 := read64 risk 197 (by omega)
  have blank : (s.readU64 (ap+181) = 0 ∧ s.readU64 (ap+189) = 0 ∧ s.readU64 (ap+197) = 0) ↔
      Wire.read a.data 181 24 = 0 := by
    rw [empty,← lo,← hi,← epoch]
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
  simp only [after,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,loadU8,rawLoadU8,SolanaM.require,
    Bool.and_eq_true,decide_eq_true_eq,beq_iff_eq,and_assoc,blank,pos]
  by_cases good : 0 ≤ e.clock.time ∧ Wire.read a.data 181 24 = 0
  · rw [ite_eq_left good]
    simp only [SolanaM.pure]
    simp only [beq_iff_eq] at periodEq
    rw [periodEq]
    have bound : now.toNat < 2^63 := UInt64.lt_iff_toNat_lt.mp (pos.mpr good.1)
    have val : e.clock.time.toNat = now.toNat := by
      rw [← clock,BitVec.toInt_eq_toNat_cond,UInt64.toNat_toBitVec];omega
    rw [ObserveProof.boundary s now _ bound valid]
    simp only [deadline,val,good.1,good.2,true_and]
    split <;> simp_all only [SvmStep.ok.injEq,true_and,false_and,reduceCtorEq,eq_comm]
  · rw [ite_eq_right good]
    simp only [SolanaM.fail,reduceCtorEq]
    grind

def validate (st a msg n : Ptr) : SolanaM UInt64 := do
  before st a msg n
  let now ← ObserveRisk.readTime
  after a msg now

structure Inputs (s : SvmState) (sp ap msg n : Ptr) (e : Env) (st a : Raw) (ix : Bytes) : Prop where
  form : Form ix n
  clock : ObserveRisk.Clock s e
  bytes : BytesAt s msg ix
  state : BytesAt s sp st.data
  risk : BytesAt s ap a.data
  ss : st.data.length = 51
  sz : a.data.length = 243
  above : s.stackSp.toNat ≤ ap.toNat
  ixAbove : s.stackSp.toNat ≤ msg.toNat

theorem decision {s : SvmState} {sp ap msg n : Ptr} {e : Env} {ix : Bytes} {st a : Raw}
    (h : Inputs s sp ap msg n e st a ix) (k : UInt64) (t : SvmState) :
    validate sp ap msg n s = .ok k t ↔ eligible e st a ix n ∧
    k = UInt64.ofNat (deadline e ix) ∧ t = stamp s := by
  have front := first h.form h.bytes h.state h.risk h.ss h.sz
  obtain ⟨clock,frame⟩ := ObserveRisk.time h.clock
  have tail := last h.form (OwnerScratch.keepInput h.bytes h.ixAbove (GovernInput.below frame))
    (OwnerScratch.keepInput h.risk h.above (GovernInput.below frame)) h.sz _ h.clock.time k t
  rw [validate,bind_ok_iff,OwnerContext.one]
  constructor
  · rintro ⟨u,ok,rest⟩
    obtain ⟨⟨flag,kind,init,params⟩,rfl⟩ := (front u).mp ok
    obtain ⟨v,w,call,done⟩ := (bind_ok_iff ..).mp rest
    rw [clock] at call
    cases call
    obtain ⟨⟨pos,blank,small⟩,out⟩ := tail.mp done
    exact ⟨⟨flag,kind,init,params,pos,blank,small⟩,out⟩
  · rintro ⟨⟨flag,kind,init,params,pos,blank,small⟩,out⟩
    exact ⟨s,(front s).mpr ⟨⟨flag,kind,init,params⟩,rfl⟩,(bind_ok_iff ..).mpr
      ⟨_,_,clock,tail.mpr ⟨⟨pos,blank,small⟩,out⟩⟩⟩

end Program.ObserveTerms
