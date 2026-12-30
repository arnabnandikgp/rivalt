import ObserveAccess
import CreateGrantClock

namespace Program.ObserveRisk
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage CreateFresh

abbrev tag : Bytes := [57,4,168,117,28,100,123,236]
def ix (cap : UInt16) := tag ++ encode 2 cap.toNat
def seeds (d m : Raw) := [Creation.seed "risk_snap",field d 10 2,field m 42 4]
def deadline (e : Env) := Observation.nextTime e.clock.time.toNat 3600
def record (d m st : Raw) (cap : UInt16) (b : UInt8) (next : Nat) :=
  [130,126,177,0,82,121,170,13,7,b,1] ++ asBytes d.account.key ++ asBytes m.account.key ++
    field m 42 4 ++ Creation.zeros 88 ++ encode 2 cap.toNat ++ field st 42 8 ++
    Creation.zeros 28 ++ encode 8 next ++ [0] ++ encode 8 1 ++ Creation.zeros 21
def initialized (e : Env) (d m st a : Raw) (cap : UInt16) (b : UInt8) : Raw :=
  {a with account := {a.account with program := e.runtime.clearing}, data := record d m st cap b (deadline e)}
def eligible (e : Env) (m st : Raw) (cap : UInt16) :=
  byte st 50 = 0 ∧ key m 47 ≠ 0 ∧ cap.toNat < 10000 ∧
    0 ≤ e.clock.time ∧ deadline e < 2^63

theorem host (e : Env) (oracle : Key) (lookup : Derive) (o c d m st a y out : Raw) (cap : UInt16) :
    Observation.dispatch e oracle lookup (ix cap) [o,c,d,m,st,a,y] =
      some ([o,c,d,m,st,out,y],[]) ↔
    ObserveAccess.Authorized e o c d m st ∧ Ready o a y 0 ∧ eligible e m st cap ∧
    ∃ b, e.derive (seeds d m) = some (a.account.key,b) ∧ out = initialized e d m st a cap b := by
  have head : (ix cap).take 8 = tag := rfl
  have size : (ix cap).length = 10 := by simp [ix,tag,width]
  have bits : Wire.read (ix cap) 8 2 = cap.toNat := by
    have eq : ((ix cap).drop 8).take 2 = encode 2 cap.toNat := rfl
    rw [Wire.read,eq,roundTrip _ _ cap.toNat_lt]
  rw [ObserveAccess.Authorized,← GovernContract.root_iff]
  simp [Observation.dispatch,head,size,bits,tag,Observation.initRisk,guard,Option.bind_eq_some_iff,
    Creation.init_iff,Ready,initialized,record,seeds,eligible,deadline,List.append_assoc,and_assoc]
  exact ⟨fun ⟨pay,g,dom,listed,status,mode,src,limit,now,next,prog,wr,ex,sz,k⟩ =>
      ⟨g,dom,listed,status,pay,wr,prog,sz,ex,mode,src,limit,now,next,k⟩,
    fun ⟨g,dom,listed,status,pay,wr,prog,sz,ex,mode,src,limit,now,next,k⟩ =>
      ⟨pay,g,dom,listed,status,mode,src,limit,now,next,prog,wr,ex,sz,k⟩⟩

theorem next {s : SvmState} (now period : UInt64) (time : Int) (eq : now.toBitVec.toInt = time)
    (valid : period = 60 ∨ period = 3600) (k : UInt64) (t : SvmState) :
    (do
      SolanaM.require (now < 0x8000000000000000) 6018
      Observe.boundary now period : SolanaM UInt64) s = .ok k t ↔
      (0 ≤ time ∧ Observation.nextTime time.toNat period.toNat < 2^63) ∧
      k = UInt64.ofNat (Observation.nextTime time.toNat period.toNat) ∧ t = s := by
  have lt : now < 0x8000000000000000 ↔ 0 ≤ time := by
    rw [← eq,UInt64.lt_iff_toNat_lt,BitVec.toInt_eq_toNat_cond,UInt64.toNat_toBitVec]
    have := now.toNat_lt
    change now.toNat < 2^63 ↔ _
    omega
  by_cases pos : 0 ≤ time
  · have n : now.toNat < 2^63 := UInt64.lt_iff_toNat_lt.mp (lt.mpr pos)
    have value : time.toNat = now.toNat := by
      rw [← eq,BitVec.toInt_eq_toNat_cond,UInt64.toNat_toBitVec]
      omega
    have step := ObserveProof.boundary s now period n valid
    simp only [bind_ok_iff,OwnerContext.one,require_ok_iff,decide_eq_true_eq,lt,pos,true_and,
      exists_eq_left,step,value]
    split <;> simp_all only [SvmStep.ok.injEq,true_and,false_and,
      reduceCtorEq,eq_comm]
  · simp [bind_ok_iff,require_ok_iff,lt,pos]

open OwnerClock OwnerScratch

structure Clock (w : SvmState) (e : Env) : Prop where
  room : 40 < w.stackSp.toNat
  below : w.stackSp.toNat + 104 ≤ ACC_MEM_LO.toNat
  aligned : w.stackSp.toNat % 8 = 0
  time : w.unixTimestamp.toBitVec.toInt = e.clock.time

def readTime : SolanaM UInt64 := do
  let clock ← stackAlloc 40
  Owner.check ((← getClock clock) == 0)
  loadU64 clock 32

theorem time {w : SvmState} {e : Env} (h : Clock w e) :
    readTime w = .ok w.unixTimestamp (stamp w) ∧
    GovernInput.Frame w (stamp w) 40 := by
  have below := h.below
  have room := h.room
  have align := h.aligned
  have := ACC_MEM_LO.toNat_lt
  let outer := {w with stackSp := w.stackSp+104}
  have off : outer.stackSp.toNat = w.stackSp.toNat+104 :=
    u64_add_ofNat_toNat_noWrap (k := 104) (by omega)
  have ok : Aligned outer := ⟨by omega,by omega,by omega⟩
  obtain ⟨call,frame,quiet,read⟩ := timestamp ok off.symm
  have alloc : stackAlloc 40 w = .ok (buffer w) {w with stackSp := buffer w} := rfl
  have checked : Owner.check true (stamp w) = .ok () (stamp w) := rfl
  refine ⟨?_,?_,frame.keep,quiet⟩
  · simp only [readTime,loadU64,rawLoadU64,Bind.bind,SolanaM.bind,alloc,call,beq_self_eq_true,checked,read]
  · change (w.stackSp-40).toNat+40 = _
    rw [u64_sub_toNat_noWrap (by change 40 ≤ _;omega),show (40:Ptr).toNat = 40 by rfl]
    omega

def check (m st : Ptr) (cap : UInt16) : SolanaM Unit := do
  SolanaM.require ((← loadU8 st 50) == 0 && (← Create.nonzero (m+47)) && cap < 10000) 6007

def validate (m st : Ptr) (cap : UInt16) : SolanaM UInt64 := do
  check m st cap
  let now ← readTime
  SolanaM.require (now < 0x8000000000000000) 6018
  Observe.boundary now 3600

theorem decision {w : SvmState} {e : Env} {mp sp : Ptr} {m st : Raw}
    (h : Clock w e) (market : BytesAt w mp m.data) (state : BytesAt w sp st.data)
    (ms : m.data.length = 83) (ss : st.data.length = 51) (cap : UInt16)
    (k : Ptr) (t : SvmState) :
    validate mp sp cap w = .ok k t ↔
    eligible e m st cap ∧ k = UInt64.ofNat (deadline e) ∧ t = stamp w := by
  have nz : Create.nonzero (mp+47) w = .ok (decide (key m 47 ≠ 0)) w := CreateSignStore.nonzero (AccountImage.asKey market 47 (by omega))
  have flag : w.readU8 (sp+50) = byte st 50 := AccountImage.asByte state 50 (by omega)
  have guard (u : SvmState) : check mp sp cap w = .ok () u ↔
      (byte st 50 = 0 ∧ key m 47 ≠ 0 ∧ cap.toNat < 10000) ∧ u = w := by
    simp only [check,Bind.bind,SolanaM.bind,loadU8,rawLoadU8,flag,nz,require_ok_iff,
      Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,UInt16.lt_iff_toNat_lt,and_assoc]
    rfl
  have clk := (time h).1
  rw [validate,bind_ok_iff,OwnerContext.one]
  constructor
  · rintro ⟨u,first,rest⟩
    obtain ⟨⟨mode,src,capOk⟩,rfl⟩ := (guard u).mp first
    obtain ⟨v,z,r,last⟩ := (bind_ok_iff ..).mp rest
    rw [clk] at r
    cases r
    obtain ⟨⟨pos,ok⟩,eq,rfl⟩ := (next _ 3600 _ h.time (.inr rfl) k t).mp last
    exact ⟨⟨mode,src,capOk,pos,ok⟩,eq,rfl⟩
  · rintro ⟨⟨mode,src,capOk,pos,ok⟩,rfl,rfl⟩
    exact ⟨w,(guard w).mpr ⟨⟨mode,src,capOk⟩,rfl⟩,(bind_ok_iff ..).mpr
      ⟨_,_,clk,(next _ 3600 _ h.time (.inr rfl) _ _).mpr ⟨⟨pos,ok⟩,rfl,rfl⟩⟩⟩

end Program.ObserveRisk
