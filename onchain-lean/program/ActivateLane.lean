import ActivateLaneKey

namespace Program.ActivateLane
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch GovernInput GovernCheck ActivateLaneKey

def inspect (acc pid p : Ptr) (budget : Bool) : SolanaM Unit := do
  if budget then
    Govern.record acc pid 76 0x462906f4ce9d4e28 6011
    storeU64 p 64 0x657275736f707865
    storeU32 p 72 0x7061635f
  else
    Govern.record acc pid 69 0xdbdd449ca22fbbe7
    storeU32 p 64 0x656566

def limit (a : Ptr) (budget : Bool) : SolanaM Unit := do
  if budget then
    let assigned ← loadU64 a 60
    SolanaM.require (assigned > 0 && assigned <= (← loadU64 a 42)) 6011
  else
    SolanaM.require ((← loadU16 a 42) == 0) 6004

def kind (e : Env) (a : Raw) (budget : Bool) :=
  if budget then Header e a 76 0x462906f4ce9d4e28 else Header e a 69 0xdbdd449ca22fbbe7

def Allowed (a : Raw) (budget : Bool) :=
  if budget then 0 < word a 60 ∧ word a 60 ≤ word a 42 else Wire.read a.data 42 2 = 0

def Ready (e : Env) (m a : Raw) (budget : Bool) :=
  kind e a budget ∧ key a 10 = m.account.key ∧
    e.derive (seeds m budget) = some (a.account.key,byte a 9) ∧ Allowed a budget

variable {s t : SvmState} {m acc pid : Ptr} {e : Env} {terms a : Raw} {budget : Bool}

theorem inspected (h : View s m acc pid e terms a budget) (u : SvmState) :
    inspect acc pid (buf s) budget (start s) = .ok () u ↔ kind e a budget ∧ u = named s budget := by
  have frame := began h.room
  have im := after h.image frame
  have id := keyAfter h.id frame
  have size := h.size
  cases budget
  · have header (v : SvmState) := GovernInput.record (e := e) (t := v) im id 69
      0xdbdd449ca22fbbe7 size (by simp at size;omega)
    simp only [inspect,kind,Bool.false_eq_true,ite_false,bind_ok_iff,OwnerContext.one,header]
    simp [named,storeU32,rawStoreU32,eq_comm (a := u),and_assoc]
  · have header (v : SvmState) := GovernInput.record (e := e) (t := v) im id 76
      0x462906f4ce9d4e28 size (by simp at size;omega) 6011
    simp only [inspect,kind,ite_true,bind_ok_iff,OwnerContext.one,header]
    simp [named,storeU32,rawStoreU32,storeU64,rawStoreU64,eq_comm (a := u),and_assoc]

theorem allowed (h : View s m acc pid e terms a budget) (fr : Frame s t 112) (u : SvmState) :
    limit (AccountView.dataPtr acc) budget t = .ok () u ↔ Allowed a budget ∧ u = t := by
  have data := (after h.image fr).bytes
  have size := h.size
  have enough : 69 ≤ a.data.length := by rw [size];split <;> decide
  cases budget
  · have z : t.readU16 (AccountView.dataPtr acc+42) = 0 ↔ Wire.read a.data 42 2 = 0 := by
      rw [← UInt16.toNat_inj,UInt16.toNat_zero]
      have n : (t.readU16 (AccountView.dataPtr acc+42)).toNat = Wire.read a.data 42 2 :=
        OwnerRead.read16 data 42 (by omega)
      rw [n]
    simp only [limit,Allowed,Bool.false_eq_true,ite_false,Bind.bind,SolanaM.bind,loadU16,rawLoadU16,
      require_ok_iff,beq_iff_eq,z]
  · have assigned : t.readU64 (AccountView.dataPtr acc+60) = word a 60 :=
      OwnerRead.wordAt data 60 (by omega)
    have cap : t.readU64 (AccountView.dataPtr acc+42) = word a 42 :=
      OwnerRead.wordAt data 42 (by omega)
    simp only [limit,Allowed,ite_true,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,
      require_ok_iff,Bool.and_eq_true,decide_eq_true_eq,gt_iff_lt,assigned,cap]

theorem parts (m acc pid : Ptr) (budget : Bool) :
    Activate.lane m acc pid budget = (do
      let p ← stackAlloc 112
      inspect acc pid p budget
      requireKeyEq (AccountView.dataPtr acc+10) (AccountView.keyPtr m)
      ActivateLaneKey.lookup m acc pid p budget
      limit (AccountView.dataPtr acc) budget) := by
  cases budget <;> simp only [Activate.lane,inspect,ActivateLaneKey.lookup,limit,GovernRole.assoc,
    Bool.false_eq_true,ite_false,ite_true]

theorem run (h : View s m acc pid e terms a budget) (u : SvmState) :
    Activate.lane m acc pid budget s = .ok () u ↔
      Ready e terms a budget ∧ ActivateLaneKey.lookup m acc pid (buf s) budget (named s budget) =
        .ok () u := by
  have pre : Frame s (named s budget) 112 := by
    have first := name h.room budget
    exact ⟨by rw [first.sp];exact level h.room,first.keep,by cases budget <;> rfl⟩
  have size := h.size
  have link := GovernInput.linked (after h.image pre) (keyAfter h.market pre) 10
    (by rw [size];split <;> decide)
  have alloc : stackAlloc 112 s = .ok (buf s) (start s) := rfl
  have rule := ActivateLaneKey.checked h
  rw [parts]
  simp only [bind_ok_iff,OwnerContext.one,alloc,SvmStep.ok.injEq,requireKeyEq_ok_iff]
  constructor
  · rintro ⟨_,_,⟨rfl,rfl⟩,v,op,z,⟨key,same⟩,w,lookup,last⟩
    subst z
    obtain ⟨head,eq⟩ := (inspected h v).mp op
    subst v
    obtain ⟨bound,rfl⟩ := (allowed h (rule.frame _ lookup) u).mp last
    exact ⟨⟨head,link.mp key,rule.iff.mp ⟨_,lookup⟩,bound⟩,lookup⟩
  · rintro ⟨⟨head,key,_,bound⟩,lookup⟩
    exact ⟨_,_,⟨rfl,rfl⟩,_,(inspected h _).mpr ⟨head,rfl⟩,_,⟨link.mpr key,rfl⟩,_,lookup,
      (allowed h (rule.frame _ lookup) _).mpr ⟨bound,rfl⟩⟩

theorem checked (h : View s m acc pid e terms a budget) :
    Spec s (Activate.lane m acc pid budget s) 112 (Ready e terms a budget) := by
  have rule := ActivateLaneKey.checked h
  refine ⟨⟨?_,?_⟩,fun t ok => rule.frame t ((run h t).mp ok).2⟩
  · rintro ⟨t,ok⟩;exact ((run h t).mp ok).1
  · intro good
    obtain ⟨u,lookup⟩ := rule.iff.mpr good.2.2.1
    exact ⟨u,(run h u).mpr ⟨good,lookup⟩⟩

end Program.ActivateLane
