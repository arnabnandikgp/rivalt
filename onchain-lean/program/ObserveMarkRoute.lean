import ObserveRefresh

namespace Program.ObserveMarkRoute
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage

structure Slots where
  d : Ptr
  m : Ptr
  st : Ptr
  a : Ptr
  fund : Ptr
  feed : Ptr
  pid : Ptr

abbrev ptr (s : SvmState) := s.stackSp-40
def start (s : SvmState) := {s with stackSp := ptr s}

def slots (i : Ptr) (xs : List SerializedAccSpec) (last : Nat) (len : Ptr) : Slots :=
  ⟨accPtr i xs 0,accPtr i xs 1,accPtr i xs 2,accPtr i xs 3,accPtr i xs 4,accPtr i xs last,
    OwnerPair.program i xs len⟩

abbrev fiveTag : Bytes := [96,255,218,190,227,253,105,8]
abbrev sixTag : Bytes := [22,153,241,216,30,226,147,204]
abbrev auth (x : Slots) (profile : UInt8) := Observe.inputs x.d x.m x.st x.a x.pid profile
abbrev fund (x : Slots) := Observe.funding x.m x.fund x.pid
abbrev refresh (x : Slots) (clock : Ptr) := Observe.refresh (AccountView.dataPtr x.m)
  (AccountView.dataPtr x.st) (AccountView.dataPtr x.a) x.feed clock
abbrev retain (x : Slots) (clock : Ptr) :=
  Observe.retain (AccountView.dataPtr x.a) (AccountView.dataPtr x.fund) clock

def fiveSteps (x : Slots) (clock : Ptr) : SolanaM Unit := do
  auth x 1
  refresh x clock

def sixSteps (x : Slots) (clock : Ptr) : SolanaM Unit := do
  auth x 2
  fund x
  refresh x clock
  retain x clock
  return ()

theorem five {s : SvmState} {i len : Ptr} {xs : List SerializedAccSpec}
    (hv : ValidSerializedInput (start s) i xs len) (wide : 8 ≤ len) (count : xs.length = 5)
    (im : BytesAt s (OwnerPair.message i xs) (fiveTag)) :
    Observe.entry i s = fiveSteps (slots i xs 4 len) (ptr s) (start s) := by
  have num : Input.numAccounts i s = .ok 5 s := by
    have eq := hv.numAccsEq
    rw [count] at eq
    simp only [Input.numAccounts,rawLoadU64]
    exact congrArg (fun v => SvmStep.ok v s) eq
  have alloc : stackAlloc 40 s = .ok (ptr s) (start s) := rfl
  have parse := hv.parse5_valid (by omega)
  have ok : ∀ t, Owner.check true t = .ok () t := fun _ => rfl
  have head : (start s).readU64 (OwnerPair.message i xs) = 0x0869fde3bedaff60 :=
    (AccountImage.tagEq im (by decide) _).mpr rfl
  unfold OwnerPair.message at head
  simp only [Observe.entry,Bind.bind,SolanaM.bind,num,alloc,parse,
    show ((5:UInt64) == 9) = false by decide,
    show ((5:UInt64) == 7) = false by decide,
    show ((5:UInt64) == 6) = false by decide,
    decide_eq_true wide,Bool.false_eq_true,ite_false,beq_self_eq_true,ok,loadU64,rawLoadU64,UInt64.add_zero,head]
  rfl

theorem six {s : SvmState} {i len : Ptr} {xs : List SerializedAccSpec}
    (hv : ValidSerializedInput (start s) i xs len) (wide : 8 ≤ len) (count : xs.length = 6)
    (im : BytesAt s (OwnerPair.message i xs) (sixTag)) :
    Observe.entry i s = sixSteps (slots i xs 5 len) (ptr s) (start s) := by
  have num : Input.numAccounts i s = .ok 6 s := by
    have eq := hv.numAccsEq
    rw [count] at eq
    simp only [Input.numAccounts,rawLoadU64]
    exact congrArg (fun v => SvmStep.ok v s) eq
  have alloc : stackAlloc 40 s = .ok (ptr s) (start s) := rfl
  have parse := hv.parse6_valid (by omega)
  have ok : ∀ t, Owner.check true t = .ok () t := fun _ => rfl
  have head : (start s).readU64 (OwnerPair.message i xs) = 0xcc93e21ed8f19916 :=
    (AccountImage.tagEq im (by decide) _).mpr rfl
  unfold OwnerPair.message at head
  simp only [Observe.entry,Bind.bind,SolanaM.bind,num,alloc,parse,
    show ((6:UInt64) == 9) = false by decide,
    show ((6:UInt64) == 7) = false by decide,
    decide_eq_true wide,Bool.false_eq_true,ite_false,beq_self_eq_true,ite_true,ok,loadU64,rawLoadU64,UInt64.add_zero,head]
  rfl

theorem sameId {e : Env} {d m st a : Raw} {profile : UInt8}
    (h : ObserveAccess.Readable e d m st a profile) : field a 75 4 = field m 42 4 := by
  have r := h.2.2.1.1
  simp only [Governance.risk,Bool.and_eq_true,beq_iff_eq] at r
  exact r.1.2

theorem lifted {s t post : SvmState} {k : Nat} {ap : Ptr} {c : RiskWire.Clock} {r : Raw} {ev : Bytes}
    (fr : GovernInput.Frame (start s) t k) (h : ObservePublish.Effect t post ap (ptr s) c r ev) :
    ObservePublish.Effect s post ap (ptr s) c r ev := by
  refine ⟨h.snap,h.size,h.time,?_,h.trace.trans (OwnerEmit.loggedTrace _ fr.trace)⟩
  intro x hi no
  rw [h.frame x hi no,fr.keep x (show (ptr s).toNat ≤ x.toNat by omega)]
  rfl

theorem fiveRun (x : Slots) (clock : Ptr) (s post : SvmState) :
    fiveSteps x clock s = .ok () post ↔ ∃ t, auth x 1 s = .ok () t ∧ refresh x clock t = .ok () post := by
  simp only [fiveSteps,bind_ok_iff,OwnerContext.one]

theorem sixRun (x : Slots) (clock : Ptr) (s post : SvmState) :
    sixSteps x clock s = .ok () post ↔ ∃ t u v, auth x 2 s = .ok () t ∧ fund x t = .ok () u ∧
      refresh x clock u = .ok () v ∧ retain x clock v = .ok () post := by
  simp [sixSteps,bind_ok_iff,OwnerContext.one]

end Program.ObserveMarkRoute
