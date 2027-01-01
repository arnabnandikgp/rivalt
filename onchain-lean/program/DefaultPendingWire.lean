import DefaultPending
import DefaultPendingRule
import BankCreationParent

namespace Program.DefaultPendingWire
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open BankWire
open SetupDispatch (advance)
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}

abbrev tag : Bytes := DefaultPendingRule.selector
abbrev Selector (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  (BankWire.message s p xs len).take 8 = tag
theorem decode (h : BankObserved.Input s p xs len) :
    DefaultPending.entry p s =
      if Selector s p xs len then
        if 11 ≤ xs.length then
          if 16 ≤ len then
            DefaultPending.parse p (OwnerPair.program p xs len) (OwnerPair.message p xs)
              (UInt64.ofNat xs.length - 11) s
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
  unfold DefaultPending.entry
  rw [advance _ num,first,advance _ after,advance _ size]
  have n : (BankWire.message s p xs len).length = len.toNat := BankWire.length ..
  by_cases wide : 8 ≤ len
  · have allow : SolanaM.require (len >= 8) Err.invalidInstructionData s = .ok () s := by
      simp only [SolanaM.require,ge_iff_le,decide_eq_true wide,ite_true,SolanaM.pure]
    rw [advance _ allow,advance _ read]
    have width : 8 ≤ len.toNat := UInt64.le_iff_toNat_le.mp wide
    have test : (s.readU64 (OwnerPair.message p xs) = 0x4810169563e649cb) ↔ Selector s p xs len :=
      AccountImage.tagEq (BankLayout.instruction h.wire h.low).2.1 (by omega) _
    have count : (11 : Ptr) ≤ UInt64.ofNat xs.length ↔ 11 ≤ xs.length := by
      rw [UInt64.le_iff_toNat_le,UInt64.toNat_ofNat',Nat.mod_eq_of_lt wire.lenLt64]
      rfl
    simp only [Bind.bind,SolanaM.bind,SolanaM.require,beq_iff_eq,test,
      decide_eq_true_eq,ge_iff_le,count]
    by_cases sel : Selector s p xs len
    · rw [ite_eq_left sel,ite_eq_left sel]
      by_cases enough : 11 ≤ xs.length
      · rw [ite_eq_left enough,ite_eq_left enough]
        by_cases valid : 16 ≤ len
        · rw [ite_eq_left valid,ite_eq_left valid];rfl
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
  g : Ptr
  d : Ptr
  m : Ptr
  st : Ptr
  risk : Ptr
  ma : Ptr
  ip : Ptr
  l : Ptr
  r : Ptr
  dst : Ptr
  sys : Ptr
  first : Ptr
  pid : Ptr
  ix : Ptr
  len : Ptr

def slots (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) : Slots :=
  ⟨accPtr p xs 0,accPtr p xs 1,accPtr p xs 2,accPtr p xs 3,accPtr p xs 4,accPtr p xs 5,
    accPtr p xs 6,accPtr p xs 7,accPtr p xs 8,accPtr p xs 9,accPtr p xs 10,accPtr p xs 11,
    OwnerPair.program p xs len,OwnerPair.message p xs,len⟩

open DefaultPendingAccounts
open AccountView (dataPtr)

abbrev headers (q : Slots) : SolanaM Unit := do
  publicRows q.g q.d q.m q.st q.risk q.pid
  privateRows q.ma q.ip q.l q.r q.pid
  destination q.dst q.sys

abbrev allocate (q : Slots) :=
  DefaultPendingAccounts.allocate q.g q.d q.m q.dst q.sys q.pid q.ix

abbrev accounts (q : Slots) :=
  parents q.d q.m q.st q.risk q.ma q.ip q.l q.r q.pid

abbrev verify (q : Slots) (n delta clock : Ptr) :=
  DefaultPending.eligibility q.pid q.first n (dataPtr q.st)
    (dataPtr q.risk) (dataPtr q.ip) (dataPtr q.l) (dataPtr q.r) delta clock

abbrev publish (q : Slots) (delta clock : Ptr) (k : UInt8) : SolanaM Unit := do
  DefaultPending.mark (dataPtr q.risk) delta
  DefaultPending.write q.d q.m (dataPtr q.risk) q.ip (dataPtr q.r) q.dst q.ix delta clock k
  DefaultPending.update (dataPtr q.risk) q.ix
  DefaultPending.event (dataPtr q.risk) q.dst

def body (q : Slots) (n : Ptr) (k : UInt8) : SolanaM Unit := do
  accounts q
  SolanaM.require (n <= 64) 6011
  DefaultPending.extra q.first n
  let delta ← stackAlloc 32
  let clock ← stackAlloc 40
  verify q n delta clock
  DefaultPending.policy (dataPtr q.risk) q.ix
  publish q delta clock k

def route (q : Slots) (n : Ptr) : SolanaM Unit := do
  headers q
  let k ← allocate q
  body q n k

theorem parsed (h : BankObserved.Input s p xs len) (many : 11 ≤ xs.length) :
    DefaultPending.parse p (OwnerPair.program p xs len) (OwnerPair.message p xs)
      (UInt64.ofNat xs.length - 11) s =
      route (slots p xs len) (UInt64.ofNat xs.length - 11) s := by
  have first : Input.firstAccount p = accPtr p xs 0 := by
    unfold accPtr Input.firstAccount
    have offset : accOffsetNat xs 0 = 0 := by cases xs <;> rfl
    rw [offset]
    exact (UInt64.add_zero _).symm
  rw [DefaultPending.parse,first]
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
  simp only [route,headers,body,publish,slots,GovernRole.assoc]

end Program.DefaultPendingWire
