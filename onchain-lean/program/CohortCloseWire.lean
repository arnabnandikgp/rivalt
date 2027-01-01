import CohortClose
import CohortCloseRule
import FlatDefaultWire

namespace Program.CohortCloseWire
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open BankWire
open SetupDispatch (advance)
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
abbrev tag : Bytes := CohortCloseRule.selector
abbrev Selector (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  (BankWire.message s p xs len).take 8 = tag
theorem decode (h : BankObserved.Input s p xs len) :
    CohortClose.entry p s =
      if Selector s p xs len then
        if 23 ≤ xs.length then
          if 68 ≤ len then
            CohortClose.parse p (OwnerPair.program p xs len) (OwnerPair.message p xs)
              len (UInt64.ofNat xs.length - 23) s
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
  unfold CohortClose.entry
  rw [advance _ num,first,advance _ after,advance _ size]
  have n : (BankWire.message s p xs len).length = len.toNat := BankWire.length ..
  by_cases wide : 8 ≤ len
  · have allow : SolanaM.require (len >= 8) Err.invalidInstructionData s = .ok () s := by
      simp only [SolanaM.require,ge_iff_le,decide_eq_true wide,ite_true,SolanaM.pure]
    rw [advance _ allow,advance _ read]
    have width : 8 ≤ len.toNat := UInt64.le_iff_toNat_le.mp wide
    have test : (s.readU64 (OwnerPair.message p xs) = 0xf1c4d223d6311d8a) ↔ Selector s p xs len :=
      AccountImage.tagEq (BankLayout.instruction h.wire h.low).2.1 (by omega) _
    have count : (23 : Ptr) ≤ UInt64.ofNat xs.length ↔ 23 ≤ xs.length := by
      rw [UInt64.le_iff_toNat_le,UInt64.toNat_ofNat',Nat.mod_eq_of_lt wire.lenLt64]
      rfl
    simp only [Bind.bind,SolanaM.bind,SolanaM.require,beq_iff_eq,test,
      decide_eq_true_eq,ge_iff_le,count]
    by_cases sel : Selector s p xs len
    · rw [ite_eq_left sel,ite_eq_left sel]
      by_cases enough : 23 ≤ xs.length
      · rw [ite_eq_left enough,ite_eq_left enough]
        by_cases exactSize : 68 ≤ len
        · rw [ite_eq_left exactSize,ite_eq_left exactSize];rfl
        · rw [ite_eq_right exactSize,ite_eq_right exactSize];rfl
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
  payer : Ptr
  d : Ptr
  m : Ptr
  i : Ptr
  mint : Ptr
  a : Ptr
  v : Ptr
  l : Ptr
  x : Ptr
  w : Ptr
  pool : Ptr
  j : Ptr
  tok : Ptr
  st : Ptr
  risk : Ptr
  ly : Ptr
  ma : Ptr
  ip : Ptr
  ex : Ptr
  c : Ptr
  r : Ptr
  g : Ptr
  sys : Ptr
  first : Ptr
  n : Ptr
  pid : Ptr
  ix : Ptr
  len : Ptr

def Slots.cash (q : Slots) : FlatDefaultWire.Slots :=
  ⟨q.d,q.m,q.st,q.risk,q.ma,q.ip,q.ly,q.ex,q.i,q.mint,q.a,q.v,q.l,q.x,q.w,q.pool,
    q.j,q.c,q.tok,q.pid,q.ix,q.len⟩

def Slots.posts (q : Slots) : CohortCloseCreateRule.Slots :=
  ⟨q.payer,q.d,q.r,q.g,q.sys,q.pid,q.ix⟩

def slots (p len : Ptr) (xs : List SerializedAccSpec) : Slots :=
  ⟨accPtr p xs 0,accPtr p xs 1,accPtr p xs 2,accPtr p xs 3,accPtr p xs 4,
    accPtr p xs 5,accPtr p xs 6,accPtr p xs 7,accPtr p xs 8,accPtr p xs 9,
    accPtr p xs 10,accPtr p xs 11,accPtr p xs 12,accPtr p xs 13,accPtr p xs 14,
    accPtr p xs 15,accPtr p xs 16,accPtr p xs 17,accPtr p xs 18,accPtr p xs 19,
    accPtr p xs 20,accPtr p xs 21,accPtr p xs 22,accPtr p xs 23,UInt64.ofNat xs.length - 23,
    OwnerPair.program p xs len,OwnerPair.message p xs,len⟩

def init (q : Slots) :=
  CohortCloseAccounts.prepare q.payer q.d q.m q.i q.mint q.a q.v q.l q.x q.w
    q.pool q.j q.tok q.st q.risk q.ly q.ma q.ip q.ex q.c q.r q.g q.sys q.pid q.ix q.len

def run (q : Slots) :=
  CohortClose.resolve q.d q.m q.i q.mint q.a q.v q.l q.w q.pool q.j q.tok q.st q.risk q.ly
    q.ma q.ip q.ex q.c q.r q.g q.first q.pid q.ix q.n

def route (q : Slots) : SolanaM Unit := do
  init q
  run q

theorem parsed (h : BankObserved.Input s p xs len) (many : 23 ≤ xs.length) :
    CohortClose.parse p (OwnerPair.program p xs len) (OwnerPair.message p xs)
              len (UInt64.ofNat xs.length - 23) s =
      route (slots p len xs) s := by
  have first : Input.firstAccount p = accPtr p xs 0 := by
    unfold accPtr Input.firstAccount
    have offset : accOffsetNat xs 0 = 0 := by cases xs <;> rfl
    rw [offset]
    exact (UInt64.add_zero _).symm
  rw [CohortClose.parse,first]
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
  rw [advance _ (h.wire.nextCursor_at (k := 18) (by omega))]
  rw [advance _ (h.wire.nextCursor_at (k := 19) (by omega))]
  rw [advance _ (h.wire.nextCursor_at (k := 20) (by omega))]
  rw [advance _ (h.wire.nextCursor_at (k := 21) (by omega))]
  rw [advance _ (h.wire.nextCursor_at (k := 22) (by omega))]
  rfl

theorem enter (h : BankObserved.Input s p xs len) :
    CohortClose.entry p s = .ok () t ↔
    CohortCloseRule.selected (message s p xs len) ∧ 23 ≤ xs.length ∧
    ∃ u, init (slots p len xs) s = .ok () u ∧ run (slots p len xs) u = .ok () t := by
  have size : 68 ≤ (message s p xs len).length ↔ 68 ≤ len := by
    rw [BankWire.message,BankWire.length,UInt64.le_iff_toNat_le];rfl
  rw [decode h,CohortCloseRule.selected,size]
  change _ ↔ (Selector s p xs len ∧ _) ∧ _
  by_cases sel : Selector s p xs len
  · rw [ite_eq_left sel,and_iff_right sel]
    by_cases many : 23 ≤ xs.length
    · rw [ite_eq_left many,and_iff_right many]
      by_cases enough : 68 ≤ len
      · rw [ite_eq_left enough,parsed h many,and_iff_right enough]
        simp only [route,bind_ok_iff,OwnerContext.one]
      · simp [enough]
    · simp [many]
  · simp [sel]

end Program.CohortCloseWire
