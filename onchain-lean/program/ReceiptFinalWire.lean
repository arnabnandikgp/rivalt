import ReceiptFinalRule
import FlatDefaultWire
import AdlPermitWire

namespace Program.ReceiptFinalWire
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open BankWire
open SetupDispatch (advance)
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
abbrev tag : Bytes := ReceiptFinalRule.selector
abbrev Selector (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  (BankWire.message s p xs len).take 8 = tag
theorem decode (h : BankObserved.Input s p xs len) :
    ReceiptFinal.entry p s =
      if Selector s p xs len then
        if 14 ≤ xs.length then
          if xs.length = 14 then
            ReceiptFinal.parse p (OwnerPair.program p xs len) s
          else .err 6028 s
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
  unfold ReceiptFinal.entry
  rw [advance _ num,first,advance _ after,advance _ size]
  have n : (BankWire.message s p xs len).length = len.toNat := BankWire.length ..
  by_cases wide : 8 ≤ len
  · have allow : SolanaM.require (len >= 8) Err.invalidInstructionData s = .ok () s := by
      simp only [SolanaM.require,ge_iff_le,decide_eq_true wide,ite_true,SolanaM.pure]
    rw [advance _ allow,advance _ read]
    have width : 8 ≤ len.toNat := UInt64.le_iff_toNat_le.mp wide
    have test : (s.readU64 (OwnerPair.message p xs) = 0xac9b40e8beaf2b29) ↔ Selector s p xs len :=
      AccountImage.tagEq (BankLayout.instruction h.wire h.low).2.1 (by omega) _
    have count : (14 : Ptr) ≤ UInt64.ofNat xs.length ↔ 14 ≤ xs.length := by
      rw [UInt64.le_iff_toNat_le,UInt64.toNat_ofNat',Nat.mod_eq_of_lt wire.lenLt64]
      rfl
    have exactCount : UInt64.ofNat xs.length = 14 ↔ xs.length = 14 := by
      rw [← UInt64.toNat_inj, UInt64.toNat_ofNat',Nat.mod_eq_of_lt wire.lenLt64]
      rfl
    simp only [Bind.bind,SolanaM.bind,SolanaM.require,beq_iff_eq,test,exactCount,
      decide_eq_true_eq,ge_iff_le,count]
    by_cases sel : Selector s p xs len
    · rw [ite_eq_left sel,ite_eq_left sel]
      by_cases enough : 14 ≤ xs.length
      · rw [ite_eq_left enough,ite_eq_left enough]
        by_cases exactSize : xs.length = 14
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
  r : Ptr
  g : Ptr
  pid : Ptr
  ix : Ptr
  len : Ptr

def Slots.cash (q : Slots) : FlatDefaultWire.Slots :=
  ⟨q.d,q.m,q.r,q.r,q.r,q.r,q.r,q.r,q.i,q.mint,q.a,q.v,q.l,q.x,q.w,q.pool,q.j,q.g,q.tok,
    q.pid,q.ix,q.len⟩

def slots (p len : Ptr) (xs : List SerializedAccSpec) : Slots :=
  ⟨accPtr p xs 0,accPtr p xs 1,accPtr p xs 2,accPtr p xs 3,accPtr p xs 4,
    accPtr p xs 5,accPtr p xs 6,accPtr p xs 7,accPtr p xs 8,accPtr p xs 9,
    accPtr p xs 10,accPtr p xs 11,accPtr p xs 12,accPtr p xs 13,
    OwnerPair.program p xs len,OwnerPair.message p xs,len⟩

def init (q : Slots) :=
  ReceiptFinalAccounts.prepare q.d q.m q.i q.mint q.a q.v q.l q.x q.w q.pool q.j q.tok q.r q.g q.pid

def run (q : Slots) :=
  ReceiptFinal.settle q.d q.m q.i q.mint q.v q.l q.x q.w q.pool q.j q.tok q.r q.g

def route (q : Slots) : SolanaM Unit := do
  init q
  run q

theorem parsed (h : BankObserved.Input s p xs len) (many : xs.length = 14) :
    ReceiptFinal.parse p (OwnerPair.program p xs len) s =
      route (slots p len xs) s := by
  have first : Input.firstAccount p = accPtr p xs 0 := by
    unfold accPtr Input.firstAccount
    have offset : accOffsetNat xs 0 = 0 := by cases xs <;> rfl
    rw [offset]
    exact (UInt64.add_zero _).symm
  rw [ReceiptFinal.parse,first]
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
  rfl

theorem enter (h : BankObserved.Input s p xs len) :
    ReceiptFinal.entry p s = .ok () t ↔
    ReceiptFinalRule.selected (message s p xs len) ∧ xs.length = 14 ∧
    ∃ u, init (slots p len xs) s = .ok () u ∧ run (slots p len xs) u = .ok () t := by
  rw [decode h]
  by_cases size : xs.length = 14
  · simp only [ite_eq_left (show 14 ≤ xs.length by omega),ite_eq_left size,parsed h size]
    by_cases sel : Selector s p xs len
    · rw [ite_eq_left sel,and_iff_right (show ReceiptFinalRule.selected _ from sel)]
      simp only [route,bind_ok_iff,OwnerContext.one,and_iff_right size]
    · rw [ite_eq_right sel]
      simp [show ¬ ReceiptFinalRule.selected (message s p xs len) from sel]
  · simp only [size,false_and,and_false,ite_false]
    repeat' first | split | exact iff_false_intro (by intro h;cases h)

end Program.ReceiptFinalWire
