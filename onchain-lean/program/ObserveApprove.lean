import ObservePrice

namespace Program.ObserveApprove
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage

def window (a f clock : Ptr) : SolanaM Unit := do
  let slot ← loadU64 clock 0
  let now ← loadU64 clock 32
  let published ← loadU64 f 86
  let time ← loadU64 f 94
  let prevTime ← loadU64 a 127
  SolanaM.require (slot >= published && slot-published <= 4000 &&
    now < 0x8000000000000000 && now >= time && now-time <= 600 &&
    published >= (← loadU64 a 119) && (prevTime >= 0x8000000000000000 || time >= prevTime)) 6018

def Current (c : RiskWire.Clock) (a f : Raw) :=
  let published := Wire.read f.data 86 8
  let time := RiskWire.signed f.data 94 8
  Observation.recent c published time = true ∧ Wire.read a.data 119 8 ≤ published ∧
    RiskWire.signed a.data 127 8 ≤ time

theorem recent {s : SvmState} {ap fp clock : Ptr} {a f : Raw} {c : RiskWire.Clock}
    (im : BytesAt s fp f.data) (snap : BytesAt s ap a.data)
    (fs : f.data.length = 102) (sz : a.data.length = 243)
    (slot : (s.readU64 clock).toNat = c.slot) (time : (s.readU64 (clock+32)).toBitVec.toInt = c.time)
    (t : SvmState) : window ap fp clock s = .ok () t ↔ Current c a f ∧ t = s := by
  have pub : (s.readU64 (fp+86)).toNat = Wire.read f.data 86 8 := read64 im 86 (by omega)
  have old : (s.readU64 (ap+119)).toNat = Wire.read a.data 119 8 := read64 snap 119 (by omega)
  have ts : (s.readU64 (fp+94)).toBitVec.toInt = RiskWire.signed f.data 94 8 :=
    OwnerDelegate.signedRead (read64 im 94 (by omega))
  have prev : (s.readU64 (ap+127)).toBitVec.toInt = RiskWire.signed a.data 127 8 :=
    OwnerDelegate.signedRead (read64 snap 127 (by omega))
  simp only [window,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,UInt64.add_zero,require_ok_iff,
    ObserveProof.publication,slot,time,pub,ts,old,prev,Current,Observation.fresh_iff,and_assoc]

def source (st a feed seq : Ptr) : SolanaM Unit := do
  let prev ← loadU64 a 111
  if prev == 0 then return ()
  if ← pubkeyEq (a+79) (AccountView.keyPtr feed) then
    SolanaM.require (prev < seq) 6018
  else
    SolanaM.require ((← loadU64 a 169) < (← loadU64 st 42)) 6018

def New (st a f : Raw) := Observation.sameSource (key a 79) f.account.key (word a 111)
  (word f 46) (word a 169) (word st 42)

theorem fresh {s : SvmState} {ap sp feed : Ptr} {a st f : Raw}
    (im : BytesAt s (AccountView.dataPtr feed) f.data) (snap : BytesAt s ap a.data)
    (state : BytesAt s sp st.data) (input : AccountImage.KeyAt s (AccountView.keyPtr feed) f.account.key)
    (fs : f.data.length = 102) (sz : a.data.length = 243) (ss : st.data.length = 51) (t : SvmState) :
    source sp ap feed (s.readU64 (AccountView.dataPtr feed+46)) s = .ok () t ↔ New st a f ∧ t = s := by
  have old : s.readU64 (ap+111) = word a 111 := OwnerRead.wordAt snap 111 (by omega)
  have next : s.readU64 (AccountView.dataPtr feed+46) = word f 46 := OwnerRead.wordAt im 46 (by omega)
  have orig : s.readU64 (ap+169) = word a 169 := OwnerRead.wordAt snap 169 (by omega)
  have curr : s.readU64 (sp+42) = word st 42 := OwnerRead.wordAt state 42 (by omega)
  have addr : pubkeyEq (ap+79) (AccountView.keyPtr feed) s =
      .ok (key a 79 == f.account.key) s := by
    apply (pubkeyEq_ok_iff ..).mpr
    refine ⟨?_,rfl⟩
    apply Bool.eq_iff_iff.mpr
    rw [beq_iff_eq,decide_eq_true_eq]
    exact (AccountImage.keyEq (AccountImage.asKey snap 79 (by omega)) input).symm
  by_cases z : word a 111 = 0
  · simp [source,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,old,z,New,Observation.sameSource,
      Pure.pure,SolanaM.pure,eq_comm (a := s)]
  · by_cases same : key a 79 = f.account.key <;>
      simp only [source,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,old,next,addr,orig,curr,
        New,Observation.sameSource,Bool.or_eq_true,beq_iff_eq,same,z,ite_true,ite_false,
        require_ok_iff,decide_eq_true_eq,false_or]

theorem parts (s : SvmState) (mp sp ap feed clock : Ptr) :
    Observe.approve mp sp ap feed clock s = (do
      let fp := AccountView.dataPtr feed
      ObservePrice.check mp ap fp
      window ap fp clock
      source sp ap feed (s.readU64 (fp+46)) : SolanaM Unit) s := by
  simp only [Observe.approve,ObservePrice.check,window,source,GovernRole.assoc]
  simp only [Bind.bind,SolanaM.bind,loadU64,rawLoadU64]

structure Inputs (s : SvmState) (mp sp ap feed clock : Ptr) (m st a f : Raw)
    (c : RiskWire.Clock) : Prop where
  market : BytesAt s mp m.data
  state : BytesAt s sp st.data
  snap : BytesAt s ap a.data
  oracle : BytesAt s (AccountView.dataPtr feed) f.data
  key : AccountImage.KeyAt s (AccountView.keyPtr feed) f.account.key
  ms : m.data.length = 83
  ss : st.data.length = 51
  sz : a.data.length = 243
  fs : f.data.length = 102
  slot : (s.readU64 clock).toNat = c.slot
  now : (s.readU64 (clock+32)).toBitVec.toInt = c.time

theorem allowed (c : RiskWire.Clock) (m st a f : Raw) :
    Observation.approve c a m st f = true ↔
    ObservePrice.Valid m a f ∧ Current c a f ∧ New st a f = true := by
  simp only [Observation.approve,ObservePrice.Valid,ObservePrice.Allowed,Current,New,
    Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,and_assoc]

theorem approve {s : SvmState} {mp sp ap feed clock : Ptr} {m st a f : Raw} {c : RiskWire.Clock}
    (h : Inputs s mp sp ap feed clock m st a f c) (t : SvmState) :
    Observe.approve mp sp ap feed clock s = .ok () t ↔
    Observation.approve c a m st f ∧ t = s := by
  have price := ObservePrice.checked h.oracle h.snap h.market h.fs h.sz h.ms
  have time := recent h.oracle h.snap h.fs h.sz h.slot h.now
  have update := fresh h.oracle h.snap h.state h.key h.fs h.sz h.ss
  rw [parts,allowed]
  simp only [bind_ok_iff,OwnerContext.one]
  constructor
  · rintro ⟨u,first,v,second,third⟩
    obtain ⟨ok,rfl⟩ := (price u).mp first
    obtain ⟨pub,rfl⟩ := (time v).mp second
    obtain ⟨new,last⟩ := (update t).mp third
    exact ⟨⟨ok,pub,new⟩,last⟩
  · rintro ⟨⟨ok,pub,new⟩,rfl⟩
    exact ⟨_,(price _).mpr ⟨ok,rfl⟩,_,(time _).mpr ⟨pub,rfl⟩,(update _).mpr ⟨new,rfl⟩⟩

end Program.ObserveApprove
