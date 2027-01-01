import BackstopRegisterPlan
import BankCreationParent

namespace Program.BackstopRegisterWire
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open BankWire
open SetupDispatch (advance)
open BackstopRegister
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}

abbrev tag : Bytes := BackstopRegisterRule.selector
abbrev Selector (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  (BankWire.message s p xs len).take 8 = tag
theorem decode (h : BankObserved.Input s p xs len) :
    BackstopRegister.entry p s =
      if BackstopRegisterRule.selected (message s p xs len) then
        if 11 ≤ xs.length then BackstopRegister.parse p (OwnerPair.message p xs) len (OwnerPair.program p xs len) (UInt64.ofNat xs.length) s
        else .err Err.notEnoughAccountKeys s
      else .err Err.invalidInstructionData s := by
  have wire := h.wire
  have first : Input.firstAccount p = accPtr p xs 0 := by
    unfold accPtr Input.firstAccount
    have offset : accOffsetNat xs 0 = 0 := by cases xs <;> rfl
    rw [offset]
    exact (UInt64.add_zero _).symm
  have after : Input.skipAccounts (accPtr p xs 0) (UInt64.ofNat xs.length) s =
      .ok (afterAccsPtr p xs) s := by simpa using wire.skipAccounts_valid 0 (Nat.zero_le _)
  have num : Input.numAccounts p s = .ok (UInt64.ofNat xs.length) s := by
    simp only [Input.numAccounts,rawLoadU64,wire.numAccsEq]
  have size : rawLoadU64 (afterAccsPtr p xs) s = .ok len s := by
    simp only [rawLoadU64,wire.ixLenEq]
  have read : rawLoadU64 (afterAccsPtr p xs+8) s =
      .ok (s.readU64 (OwnerPair.message p xs)) s := rfl
  unfold BackstopRegister.entry
  rw [advance _ num,first,advance _ after,advance _ size]
  have n : (BankWire.message s p xs len).length = len.toNat := BankWire.length ..
  by_cases wide : 12 ≤ len
  · have allow : SolanaM.require (len >= 12) Err.invalidInstructionData s = .ok () s := by
      simp only [SolanaM.require,ge_iff_le,decide_eq_true wide,ite_true,SolanaM.pure]
    rw [advance _ allow,advance _ read]
    have width : 12 ≤ len.toNat := UInt64.le_iff_toNat_le.mp wide
    have test : (s.readU64 (OwnerPair.message p xs) = 0xf913de0f24a1475c) ↔ Selector s p xs len :=
      AccountImage.tagEq (BankLayout.instruction h.wire h.low).2.1 (by omega) _
    have count : (11 : Ptr) ≤ UInt64.ofNat xs.length ↔ 11 ≤ xs.length := by
      rw [UInt64.le_iff_toNat_le,UInt64.toNat_ofNat',Nat.mod_eq_of_lt wire.lenLt64]
      rfl
    simp only [Bind.bind,SolanaM.bind,SolanaM.require,beq_iff_eq,test,
      decide_eq_true_eq,ge_iff_le,count]
    have selWide : 12 ≤ (message s p xs len).length := by rw [n];exact width
    by_cases sel : Selector s p xs len
    · rw [ite_eq_left sel,ite_eq_left (show BackstopRegisterRule.selected (message s p xs len) from ⟨selWide,sel⟩)]
      by_cases enough : 11 ≤ xs.length
      · rw [ite_eq_left enough,ite_eq_left enough];rfl
      · rw [ite_eq_right enough,ite_eq_right enough];rfl
    · rw [ite_eq_right sel,ite_eq_right (show ¬ BackstopRegisterRule.selected (message s p xs len) from fun h => sel h.2)];rfl
  · have tooSmall : ¬ BackstopRegisterRule.selected (message s p xs len) := by
      intro sel
      exact wide (UInt64.le_iff_toNat_le.mpr (by rw [←n];exact sel.1))
    rw [ite_eq_right tooSmall]
    simp only [Bind.bind,SolanaM.bind,SolanaM.require,decide_eq_true_eq,ge_iff_le,wide,
      ite_false,SolanaM.fail]


structure Slots where
  g : Ptr
  o : Ptr
  c : Ptr
  d : Ptr
  m : Ptr
  b : Ptr
  src : Ptr
  root : Ptr
  pos : Ptr
  cap : Ptr
  sys : Ptr
  pid : Ptr
  ix : Ptr

def slots (p len : Ptr) (xs : List SerializedAccSpec) : Slots :=
  ⟨accPtr p xs 0,accPtr p xs 1,accPtr p xs 2,accPtr p xs 3,accPtr p xs 4,accPtr p xs 5,
    accPtr p xs 6,accPtr p xs 7,accPtr p xs 8,accPtr p xs 9,accPtr p xs 10,
    OwnerPair.program p xs len,OwnerPair.message p xs⟩

def check (q : Slots) :=
  BackstopRegister.headers q.g q.o q.c q.d q.m q.b q.src q.root q.pos q.cap q.sys q.pid

def finish (q : Slots) (k : BackstopRegisterRule.Bumps) :=
  BackstopRegister.finish q.o q.d q.m q.b q.src q.root q.pos q.cap q.ix k.root k.pos k.cap

def body (q : Slots) (len n : Ptr) : SolanaM Unit := do
  let rb ← margin q.o q.root q.sys q.pid q.ix
  let pb ← position q.o q.pos q.sys q.pid q.root q.m
  let cb ← capacity q.o q.cap q.sys q.pid q.root q.m
  parents q.g q.o q.c q.d q.m q.b q.src q.pid
  SolanaM.require (len >= 44) Err.invalidInstructionData
  if n == 11 then finish q ⟨rb,pb,cb⟩
  else
    SolanaM.require (n <= 255) 6000
    extra q.sys (n-11).toUInt8.toUInt64

def route (q : Slots) (len n : Ptr) : SolanaM Unit := do
  check q
  body q len n

theorem parsed (h : BankObserved.Input s p xs len) (many : 11 ≤ xs.length) :
    BackstopRegister.parse p (OwnerPair.message p xs) len (OwnerPair.program p xs len) (UInt64.ofNat xs.length) s =
      route (slots p len xs) len (UInt64.ofNat xs.length) s := by
  have first : Input.firstAccount p = accPtr p xs 0 := by
    unfold accPtr Input.firstAccount
    have offset : accOffsetNat xs 0 = 0 := by cases xs <;> rfl
    rw [offset]
    exact (UInt64.add_zero _).symm
  rw [BackstopRegister.parse,first]
  rw [advance _ (h.wire.nextCursor_at (k := 0) (by omega))]
  rw [advance _ (h.wire.nextCursor_at (k := 1) (by omega))]
  rw [advance _ (h.wire.nextCursor_at (k := 2) (by omega))]
  rw [advance _ (h.wire.nextCursor_at (k := 3) (by omega))]
  rw [advance _ (h.wire.nextCursor_at (k := 4) (by omega))]
  rw [advance _ (h.wire.nextCursor_at (k := 5) (by omega))]
  rw [advance _ (h.wire.nextCursor_at (k := 6) (by omega))]
  rw [advance _ (h.wire.nextCursor_at (k := 7) (by omega))]
  rw [advance _ (h.wire.nextCursor_at (k := 8) (by omega))]
  rw [advance _ (h.wire.nextCursor_at (k := 9) (by omega))]
  rfl

theorem scan (x n : Ptr) (s t : SvmState) :
    BackstopRegister.extra x n s ≠ .ok () t := by
  rw [BackstopRegister.extra]
  split
  · intro ok
    cases ok
  next h =>
    intro ok
    simp only [bind_ok_iff] at ok
    obtain ⟨y,_,_,_,_,_,_,w,_,last⟩ := ok
    exact scan y (n-1) w t last
termination_by n.toNat
decreasing_by
  have h : n ≠ 0 := by assumption
  have nz : n.toNat ≠ 0 := fun e => h (UInt64.toNat_inj.mp (by rw [e]; rfl))
  have one : (1 : UInt64).toNat = 1 := rfl
  change (n - 1).toNat < n.toNat
  rw [UInt64.toNat_sub_of_le, one]
  · omega
  · exact UInt64.le_iff_toNat_le.mpr (by rw [one]; omega)

end Program.BackstopRegisterWire
