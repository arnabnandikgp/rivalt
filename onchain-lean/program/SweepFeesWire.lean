import SweepFeesRule
import TopUpInsuranceWire
import BankWithdrawalCursor

namespace Program.SweepFeesWire
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open BankWire
open SetupDispatch (advance)
open SweepFees
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}

abbrev tag : Bytes := SweepFeesRule.selector
abbrev Selector (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  (BankWire.message s p xs len).take 8 = tag
theorem decode (h : BankObserved.Input s p xs len) :
    SweepFees.entry p s =
      if SweepFeesRule.selected (message s p xs len) then
        if 11 ≤ xs.length then SweepFees.parse p (OwnerPair.program p xs len) (UInt64.ofNat xs.length) s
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
  unfold SweepFees.entry
  rw [advance _ num,first,advance _ after,advance _ size]
  have n : (BankWire.message s p xs len).length = len.toNat := BankWire.length ..
  by_cases wide : 8 ≤ len
  · have allow : SolanaM.require (len >= 8) Err.invalidInstructionData s = .ok () s := by
      simp only [SolanaM.require,ge_iff_le,decide_eq_true wide,ite_true,SolanaM.pure]
    rw [advance _ allow,advance _ read]
    have width : 8 ≤ len.toNat := UInt64.le_iff_toNat_le.mp wide
    have test : (s.readU64 (OwnerPair.message p xs) = 0x942242764762e1af) ↔ Selector s p xs len :=
      AccountImage.tagEq (BankLayout.instruction h.wire h.low).2.1 (by omega) _
    have count : (11 : Ptr) ≤ UInt64.ofNat xs.length ↔ 11 ≤ xs.length := by
      rw [UInt64.le_iff_toNat_le,UInt64.toNat_ofNat',Nat.mod_eq_of_lt wire.lenLt64]
      rfl
    simp only [Bind.bind,SolanaM.bind,SolanaM.require,beq_iff_eq,test,
      decide_eq_true_eq,ge_iff_le,count]
    have selWide : 8 ≤ (message s p xs len).length := by rw [n];exact width
    by_cases sel : Selector s p xs len
    · rw [ite_eq_left sel,ite_eq_left (show SweepFeesRule.selected (message s p xs len) from ⟨selWide,sel⟩)]
      by_cases enough : 11 ≤ xs.length
      · rw [ite_eq_left enough,ite_eq_left enough];rfl
      · rw [ite_eq_right enough,ite_eq_right enough];rfl
    · rw [ite_eq_right sel,ite_eq_right (show ¬ SweepFeesRule.selected (message s p xs len) from fun h => sel h.2)];rfl
  · have tooSmall : ¬ SweepFeesRule.selected (message s p xs len) := by
      intro sel
      exact wide (UInt64.le_iff_toNat_le.mpr (by rw [←n];exact sel.1))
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
  f : Ptr
  tok : Ptr
  c0 : Ptr
  c1 : Ptr
  c2 : Ptr
  c3 : Ptr
  pid : Ptr

def Slots.ins (q : Slots) : TopUpInsuranceWire.Slots :=
  ⟨q.x,q.d,q.m,q.i,q.mint,q.a,q.v,q.w,q.tok,q.pid⟩

def slots (p len : Ptr) (xs : List SerializedAccSpec) : Slots :=
  ⟨accPtr p xs 0,accPtr p xs 1,accPtr p xs 2,accPtr p xs 3,accPtr p xs 4,accPtr p xs 5,
    accPtr p xs 6,accPtr p xs 7,accPtr p xs 8,accPtr p xs 9,accPtr p xs 10,
    accPtr p xs 11,accPtr p xs 12,accPtr p xs 13,accPtr p xs 14,OwnerPair.program p xs len⟩

def init (q : Slots) :=
  prepare q.d q.m q.i q.mint q.a q.v q.l q.x q.w q.f q.tok q.pid

def witnesses (q : Slots) := counters q.m q.c0 q.c1 q.c2 q.c3 q.pid

def run (q : Slots) :=
  applySweep q.d q.m q.i q.mint q.v q.l q.x q.w q.f q.tok q.c0 q.c1 q.c2 q.c3

def suffix (q : Slots) : SolanaM Unit := do
  let a ← AccountView.nextCursor q.tok
  let b ← AccountView.nextCursor a
  let c ← AccountView.nextCursor b
  let z ← AccountView.nextCursor c
  counters q.m a b c z q.pid
  applySweep q.d q.m q.i q.mint q.v q.l q.x q.w q.f q.tok a b c z

def route (q : Slots) (count : Ptr) : SolanaM Unit := do
  init q
  SolanaM.require (count <= 75) 6011
  SolanaM.require (count == 15) 6013
  suffix q

theorem parsed (h : BankObserved.Input s p xs len) (many : 11 ≤ xs.length) :
    SweepFees.parse p (OwnerPair.program p xs len) (UInt64.ofNat xs.length) s =
      route (slots p len xs) (UInt64.ofNat xs.length) s := by
  have first : Input.firstAccount p = accPtr p xs 0 := by
    unfold accPtr Input.firstAccount
    have offset : accOffsetNat xs 0 = 0 := by cases xs <;> rfl
    rw [offset]
    exact (UInt64.add_zero _).symm
  rw [SweepFees.parse,first]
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

theorem path {n : Ptr} {q : Slots} :
    route q n s = .ok () t ↔ n = 15 ∧ ∃ u, init q s = .ok () u ∧ suffix q u = .ok () t := by
  simp only [route,bind_ok_iff,OwnerContext.one,require_ok_iff,beq_iff_eq,decide_eq_true_eq]
  constructor
  · rintro ⟨u,a,v,⟨_,rfl⟩,w,⟨rfl,rfl⟩,b⟩
    exact ⟨rfl,_,a,b⟩
  · rintro ⟨rfl,u,a,b⟩
    exact ⟨u,a,u,⟨by decide,rfl⟩,u,⟨rfl,rfl⟩,b⟩

theorem next {k : Nat} (h : BankObserved.Input s p xs len) (sz : xs.length = 15)
    (fr : GovernInput.Frame s t k) :
    suffix (slots p len xs) t = (witnesses (slots p len xs) >>= fun _ => run (slots p len xs)) t := by
  simp only [suffix,slots]
  rw [advance _ (BankWithdrawalCursor.next h fr (i:=10) (by omega))]
  rw [advance _ (BankWithdrawalCursor.next h fr (i:=11) (by omega))]
  rw [advance _ (BankWithdrawalCursor.next h fr (i:=12) (by omega))]
  rw [advance _ (BankWithdrawalCursor.next h fr (i:=13) (by omega))]
  rfl

end Program.SweepFeesWire
