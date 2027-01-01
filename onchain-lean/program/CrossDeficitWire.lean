import CrossDeficit
import CrossDeficitRule
import BankCreationParent

namespace Program.CrossDeficitWire
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open BankWire
open SetupDispatch (advance)
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}

abbrev tag : Bytes := CrossDeficitRule.selector
abbrev Selector (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  (BankWire.message s p xs len).take 8 = tag
theorem decode (h : BankObserved.Input s p xs len) :
    CrossDeficit.entry p s =
      if Selector s p xs len then
        if 3 ≤ xs.length then
          if 24 ≤ len then
            CrossDeficit.parse p (OwnerPair.program p xs len)
              (UInt64.ofNat xs.length - 3) (OwnerPair.message p xs) s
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
  unfold CrossDeficit.entry
  rw [advance _ num,first,advance _ after,advance _ size]
  have n : (BankWire.message s p xs len).length = len.toNat := BankWire.length ..
  by_cases wide : 8 ≤ len
  · have allow : SolanaM.require (len >= 8) Err.invalidInstructionData s = .ok () s := by
      simp only [SolanaM.require,ge_iff_le,decide_eq_true wide,ite_true,SolanaM.pure]
    rw [advance _ allow,advance _ read]
    have width : 8 ≤ len.toNat := UInt64.le_iff_toNat_le.mp wide
    have test : (s.readU64 (OwnerPair.message p xs) = 0x2c6dd5ee3180b0bb) ↔ Selector s p xs len :=
      AccountImage.tagEq (BankLayout.instruction h.wire h.low).2.1 (by omega) _
    have count : (3 : Ptr) ≤ UInt64.ofNat xs.length ↔ 3 ≤ xs.length := by
      rw [UInt64.le_iff_toNat_le,UInt64.toNat_ofNat',Nat.mod_eq_of_lt wire.lenLt64]
      rfl
    simp only [Bind.bind,SolanaM.bind,SolanaM.require,beq_iff_eq,test,
      decide_eq_true_eq,ge_iff_le,count]
    by_cases sel : Selector s p xs len
    · rw [ite_eq_left sel,ite_eq_left sel]
      by_cases enough : 3 ≤ xs.length
      · rw [ite_eq_left enough,ite_eq_left enough]
        by_cases valid : 24 ≤ len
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
  domain : Ptr
  margin : Ptr
  session : Ptr
  first : Ptr
  pid : Ptr
  ix : Ptr

def slots (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) : Slots :=
  ⟨accPtr p xs 0,accPtr p xs 1,accPtr p xs 2,accPtr p xs 3,
   OwnerPair.program p xs len,OwnerPair.message p xs⟩

open AccountView (dataPtr)
def route (q : Slots) (n : Ptr) : SolanaM Unit := do
  CrossDeficitAccounts.validate q.domain q.margin q.session q.pid q.first n q.ix
  let ctx ← stackAlloc 256
  let count := (← loadU32 (dataPtr q.margin) 150).toUInt64
  CrossDeficitPortfolio.read ctx q.domain q.pid q.first n (dataPtr q.margin) count
  CrossDeficit.record ctx (dataPtr q.margin) q.session count

theorem parsed (h : BankObserved.Input s p xs len) (many : 3 ≤ xs.length) :
    CrossDeficit.parse p (OwnerPair.program p xs len) (UInt64.ofNat xs.length - 3)
      (OwnerPair.message p xs) s =
      route (slots p xs len) (UInt64.ofNat xs.length - 3) s := by
  have first : Input.firstAccount p = accPtr p xs 0 := by
    unfold accPtr Input.firstAccount
    have offset : accOffsetNat xs 0 = 0 := by cases xs <;> rfl
    rw [offset]
    exact (UInt64.add_zero _).symm
  rw [CrossDeficit.parse,first]
  rw [advance _ (h.wire.nextCursor_at (k := 0) (by omega))]
  rw [advance _ (h.wire.nextCursor_at (k := 1) (by omega))]
  rw [advance _ (h.wire.nextCursor_at (k := 2) (by omega))]
  rfl

end Program.CrossDeficitWire
