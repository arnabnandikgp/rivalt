import MarketReserves
import MarketReservesRule
import BankCreationParent

namespace Program.MarketReservesWire
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open BankWire
open SetupDispatch (advance)
open MarketReserves
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}

abbrev tag : Bytes := MarketReservesRule.selector
abbrev Selector (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  (BankWire.message s p xs len).take 8 = tag
theorem decode (h : BankObserved.Input s p xs len) :
    MarketReserves.entry p s =
      if Selector s p xs len then
        if 12 ≤ xs.length then MarketReserves.parse p (OwnerPair.program p xs len) (UInt64.ofNat xs.length) s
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
  unfold MarketReserves.entry
  rw [advance _ num,first,advance _ after,advance _ size]
  have n : (BankWire.message s p xs len).length = len.toNat := BankWire.length ..
  by_cases wide : 8 ≤ len
  · have allow : SolanaM.require (len >= 8) Err.invalidInstructionData s = .ok () s := by
      simp only [SolanaM.require,ge_iff_le,decide_eq_true wide,ite_true,SolanaM.pure]
    rw [advance _ allow,advance _ read]
    have width : 8 ≤ len.toNat := UInt64.le_iff_toNat_le.mp wide
    have test : (s.readU64 (OwnerPair.message p xs) = 0x488daa5f40851cb9) ↔ Selector s p xs len :=
      AccountImage.tagEq (BankLayout.instruction h.wire h.low).2.1 (by omega) _
    have count : (12 : Ptr) ≤ UInt64.ofNat xs.length ↔ 12 ≤ xs.length := by
      rw [UInt64.le_iff_toNat_le,UInt64.toNat_ofNat',Nat.mod_eq_of_lt wire.lenLt64]
      rfl
    simp only [Bind.bind,SolanaM.bind,SolanaM.require,beq_iff_eq,test,
      decide_eq_true_eq,ge_iff_le,count]
    by_cases sel : Selector s p xs len
    · rw [ite_eq_left sel,ite_eq_left sel]
      by_cases enough : 12 ≤ xs.length
      · rw [ite_eq_left enough,ite_eq_left enough];rfl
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
  cfg : Ptr
  domain : Ptr
  market : Ptr
  mint : Ptr
  auth : Ptr
  vault : Ptr
  ins : Ptr
  fees : Ptr
  pool : Ptr
  token : Ptr
  sys : Ptr
  pid : Ptr

def slots (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) : Slots :=
  ⟨accPtr p xs 0,accPtr p xs 1,accPtr p xs 2,accPtr p xs 3,accPtr p xs 4,accPtr p xs 5,
    accPtr p xs 6,accPtr p xs 7,accPtr p xs 8,accPtr p xs 9,accPtr p xs 10,accPtr p xs 11,
    OwnerPair.program p xs len⟩

abbrev check (q : Slots) :=
  MarketReserves.headers q.g q.cfg q.domain q.market q.mint q.auth q.vault q.ins q.fees q.pool q.token q.sys q.pid

def resolve (s : SvmState) (q : Slots) :=
  let i := s.mem q.auth
  if i == 1 then q.cfg else if i == 2 then q.domain else if i == 3 then q.market
    else if i == 4 then q.mint else q.auth

abbrev run (q : Slots) (n auth : Ptr) :=
  MarketReserves.body q.g q.cfg q.domain q.market q.mint auth q.vault q.ins q.fees q.pool q.token q.sys q.pid n

def route (q : Slots) (n : Ptr) : SolanaM Unit := do
  check q
  let auth ← MarketReserves.resolve q.auth q.cfg q.domain q.market q.mint
  run q n auth

theorem parsed (h : BankObserved.Input s p xs len) (many : 12 ≤ xs.length) :
    MarketReserves.parse p (OwnerPair.program p xs len) (UInt64.ofNat xs.length) s =
      route (slots p xs len) (UInt64.ofNat xs.length) s := by
  have first : Input.firstAccount p = accPtr p xs 0 := by
    unfold accPtr Input.firstAccount
    have offset : accOffsetNat xs 0 = 0 := by cases xs <;> rfl
    rw [offset]
    exact (UInt64.add_zero _).symm
  rw [MarketReserves.parse,first]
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
  rfl

theorem scan (x n : Ptr) (s t : SvmState) :
    MarketReserves.extra x n s ≠ .ok () t := by
  rw [MarketReserves.extra]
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

end Program.MarketReservesWire
