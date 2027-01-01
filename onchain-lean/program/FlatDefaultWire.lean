import FlatDefaultRule
import SweepFeesWire
import AdlPermitWire

namespace Program.FlatDefaultWire
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open BankWire
open SetupDispatch (advance)
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
abbrev tag : Bytes := FlatDefaultRule.selector
abbrev Selector (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  (BankWire.message s p xs len).take 8 = tag
theorem decode (h : BankObserved.Input s p xs len) :
    FlatDefault.entry p s =
      if Selector s p xs len then
        if 19 ≤ xs.length then
          if 32 ≤ len then
            if xs.length = 19 then
              FlatDefault.parse p (OwnerPair.program p xs len) (OwnerPair.message p xs) s
            else .err 6000 s
          else .err Err.invalidInstructionData s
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
  unfold FlatDefault.entry
  rw [advance _ num,first,advance _ after,advance _ size]
  have n : (BankWire.message s p xs len).length = len.toNat := BankWire.length ..
  by_cases wide : 8 ≤ len
  · have allow : SolanaM.require (len >= 8) Err.invalidInstructionData s = .ok () s := by
      simp only [SolanaM.require,ge_iff_le,decide_eq_true wide,ite_true,SolanaM.pure]
    rw [advance _ allow,advance _ read]
    have width : 8 ≤ len.toNat := UInt64.le_iff_toNat_le.mp wide
    have test : (s.readU64 (OwnerPair.message p xs) = 0x5d7c4cc8b838c073) ↔ Selector s p xs len :=
      AccountImage.tagEq (BankLayout.instruction h.wire h.low).2.1 (by omega) _
    have count : (19 : Ptr) ≤ UInt64.ofNat xs.length ↔ 19 ≤ xs.length := by
      rw [UInt64.le_iff_toNat_le,UInt64.toNat_ofNat',Nat.mod_eq_of_lt wire.lenLt64]
      rfl
    have exactCount : UInt64.ofNat xs.length = 19 ↔ xs.length = 19 := by
      rw [← UInt64.toNat_inj, UInt64.toNat_ofNat',Nat.mod_eq_of_lt wire.lenLt64]
      rfl
    simp only [Bind.bind,SolanaM.bind,SolanaM.require,beq_iff_eq,test,exactCount,
      decide_eq_true_eq,ge_iff_le,count]
    by_cases sel : Selector s p xs len
    · rw [ite_eq_left sel,ite_eq_left sel]
      by_cases enough : 19 ≤ xs.length
      · rw [ite_eq_left enough,ite_eq_left enough]
        by_cases valid : 32 ≤ len
        · rw [ite_eq_left valid,ite_eq_left valid]
          by_cases exactSize : xs.length = 19
          · rw [ite_eq_left exactSize,ite_eq_left exactSize];rfl
          · rw [ite_eq_right exactSize,ite_eq_right exactSize];rfl
        · rw [ite_eq_right valid,ite_eq_right valid];rfl
      · rw [ite_eq_right enough,ite_eq_right enough];rfl
    · rw [ite_eq_right sel,ite_eq_right sel];rfl
  · have tooSmall : ¬ Selector s p xs len := by
      intro sel
      have eq := congrArg List.length sel
      rw [List.length_take,n,show tag.length = 8 by rfl] at eq
      exact wide (UInt64.le_iff_toNat_le.mpr (by change 8 ≤ len.toNat;omega))
    rw [ite_eq_right tooSmall]
    simp only [Bind.bind,SolanaM.bind,SolanaM.require,decide_eq_true_eq,ge_iff_le,wide,
      ite_false,SolanaM.fail]

structure Slots where
  d : Ptr
  m : Ptr
  st : Ptr
  risk : Ptr
  ma : Ptr
  ip : Ptr
  layout : Ptr
  r : Ptr
  i : Ptr
  mint : Ptr
  a : Ptr
  v : Ptr
  l : Ptr
  x : Ptr
  w : Ptr
  pool : Ptr
  j : Ptr
  e : Ptr
  tok : Ptr
  pid : Ptr
  ix : Ptr
  len : Ptr

def Slots.ins (q : Slots) : TopUpInsuranceWire.Slots :=
  ⟨q.x,q.d,q.m,q.i,q.mint,q.a,q.v,q.w,q.tok,q.pid⟩

def Slots.cash (q : Slots) : SweepFeesWire.Slots :=
  ⟨q.d,q.m,q.i,q.mint,q.a,q.v,q.l,q.x,q.w,q.j,q.tok,q.st,q.ma,q.ip,q.r,q.pid⟩

def Slots.adl (q : Slots) : AdlPermitWire.Slots :=
  ⟨q.x,q.d,q.m,q.st,q.i,q.risk,q.e,q.ma,q.ip,q.layout,q.r,q.j,q.tok,q.tok,q.pid,q.ix,q.len⟩

def slots (p len : Ptr) (xs : List SerializedAccSpec) : Slots :=
  ⟨accPtr p xs 0,accPtr p xs 1,accPtr p xs 2,accPtr p xs 3,accPtr p xs 4,
    accPtr p xs 5,accPtr p xs 6,accPtr p xs 7,accPtr p xs 8,accPtr p xs 9,
    accPtr p xs 10,accPtr p xs 11,accPtr p xs 12,accPtr p xs 13,accPtr p xs 14,
    accPtr p xs 15,accPtr p xs 16,accPtr p xs 17,accPtr p xs 18,
    OwnerPair.program p xs len,OwnerPair.message p xs,len⟩

def init (q : Slots) :=
  FlatDefaultAccounts.prepare q.d q.m q.st q.risk q.ma q.ip q.layout q.r q.i q.mint q.a q.v q.l q.x q.w q.pool q.j q.e q.tok q.pid q.ix

def run (q : Slots) :=
  FlatDefault.settle q.d q.m q.st q.risk q.ma q.ip q.layout q.r q.i q.mint q.a q.v q.l q.x q.w q.pool q.j q.tok q.ix

def route (q : Slots) : SolanaM Unit := do
  init q
  run q

theorem parsed (h : BankObserved.Input s p xs len) (many : xs.length = 19) :
    FlatDefault.parse p (OwnerPair.program p xs len) (OwnerPair.message p xs) s =
      route (slots p len xs) s := by
  have first : Input.firstAccount p = accPtr p xs 0 := by
    unfold accPtr Input.firstAccount
    have offset : accOffsetNat xs 0 = 0 := by cases xs <;> rfl
    rw [offset]
    exact (UInt64.add_zero _).symm
  rw [FlatDefault.parse,first]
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
  rw [advance _ (h.wire.nextCursor_at (k := 10) (by omega))]
  rw [advance _ (h.wire.nextCursor_at (k := 11) (by omega))]
  rw [advance _ (h.wire.nextCursor_at (k := 12) (by omega))]
  rw [advance _ (h.wire.nextCursor_at (k := 13) (by omega))]
  rw [advance _ (h.wire.nextCursor_at (k := 14) (by omega))]
  rw [advance _ (h.wire.nextCursor_at (k := 15) (by omega))]
  rw [advance _ (h.wire.nextCursor_at (k := 16) (by omega))]
  rw [advance _ (h.wire.nextCursor_at (k := 17) (by omega))]
  rfl

theorem enter (h : BankObserved.Input s p xs len) :
    FlatDefault.entry p s = .ok () t ↔
    FlatDefaultRule.selected (message s p xs len) ∧ xs.length = 19 ∧
    ∃ u, init (slots p len xs) s = .ok () u ∧ run (slots p len xs) u = .ok () t := by
  rw [decode h]
  have wide : 32 ≤ len ↔ 32 ≤ (message s p xs len).length := by
    rw [UInt64.le_iff_toNat_le,message,BankWire.length]
    rfl
  by_cases size : xs.length = 19
  · simp only [ite_eq_left (show 19 ≤ xs.length by omega),ite_eq_left size,parsed h size]
    have accept : FlatDefaultRule.selected (message s p xs len) ↔
        32 ≤ len ∧ Selector s p xs len := by rw [wide]
    rw [accept,show (xs.length = 19) = True by simp [size],true_and]
    by_cases sel : Selector s p xs len
    · rw [ite_eq_left sel]
      by_cases ok : 32 ≤ len
      · rw [ite_eq_left ok]
        rw [and_iff_right ⟨ok,sel⟩]
        simp only [route,bind_ok_iff,OwnerContext.one]
      · rw [ite_eq_right ok]
        simp [ok]
    · rw [ite_eq_right sel]
      simp [sel]
  · simp only [size,false_and,and_false,ite_false]
    repeat' first | split | exact iff_false_intro (by intro h;cases h)

end Program.FlatDefaultWire
