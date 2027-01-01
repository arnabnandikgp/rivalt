import TopUpInsurance
import TopUpInsuranceRule
import BankCreationParent

namespace Program.TopUpInsuranceWire
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open TopUpInsuranceRule
variable {s t u z post : SvmState} {p len n pid : Ptr} {xs : List SerializedAccSpec}
    {rt : StartRule.Runtime} {b : Bundle} {rest input out : List Row} {msg : Bytes}
open BankWire (message)
open SetupDispatch (advance)
open CollectSequence (bind refused)
open TopUpInsurance

theorem decode (h : BankObserved.Input s p xs len) :
    TopUpInsurance.entry p s =
      if selected (message s p xs len) then
        if 9 ≤ xs.length then
          parse p (OwnerPair.program p xs len) (amount (message s p xs len)) (UInt64.ofNat xs.length) s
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

  unfold TopUpInsurance.entry
  rw [advance _ num,first,advance _ after,advance _ size]
  have length : (message s p xs len).length = len.toNat := BankWire.length ..
  by_cases wide : 16 ≤ len
  · have width : 16 ≤ (message s p xs len).length := length ▸ UInt64.le_iff_toNat_le.mp wide
    have allow : SolanaM.require (len >= 16) Err.invalidInstructionData s = .ok () s := by
      simp only [SolanaM.require,ge_iff_le,decide_eq_true wide,ite_true,SolanaM.pure]
    rw [advance _ allow,advance _ read]
    have im := (BankLayout.instruction wire h.low).2.1
    have test : s.readU64 (OwnerPair.message p xs) = 0x6e3147a3c76dbea5 ↔
        (message s p xs len).take 8 = selector := AccountImage.tagEq im (by omega) _
    have count : (9 : Ptr) ≤ UInt64.ofNat xs.length ↔ 9 ≤ xs.length := by
      rw [UInt64.le_iff_toNat_le,MakerRoute.countEq wire];rfl
    by_cases sel : selected (message s p xs len)
    · rw [ite_eq_left sel,test.mpr sel.2]
      have takeTag : SolanaM.require (0x6e3147a3c76dbea5 == (0x6e3147a3c76dbea5 : Ptr))
          Err.invalidInstructionData s = .ok () s := rfl
      rw [advance _ takeTag]
      by_cases many : 9 ≤ xs.length
      · have yes : SolanaM.require (UInt64.ofNat xs.length >= 9) Err.notEnoughAccountKeys s =
            .ok () s := (require_ok_iff ..).mpr ⟨decide_eq_true (count.mpr many),rfl⟩
        have load : rawLoadU64 (afterAccsPtr p xs+16) s = .ok (amount (message s p xs len)) s := by
          have eq := OwnerImage.read64 im 8 width
          rw [show UInt64.ofNat 8 = 8 by rfl,OwnerPair.message,UInt64.add_assoc] at eq
          apply congrArg (fun x => SvmStep.ok x s)
          exact UInt64.toNat_inj.mp (by rw [amount,←eq,UInt64.ofNat_toNat];rfl)
        rw [advance _ yes,advance _ load,ite_eq_left many]
      · rw [ite_eq_right many,decide_eq_false (mt count.mp many)]; rfl
    · have no := mt test.mp (fun x => sel ⟨width,x⟩)
      rw [ite_eq_right sel,beq_eq_false_iff_ne.mpr no];rfl
  · have no : ¬selected (message s p xs len) :=
      fun k => wide (UInt64.le_iff_toNat_le.mpr (length ▸ k.1))
    rw [ite_eq_right no,decide_eq_false wide];rfl

structure Slots where
  g : Ptr
  domain : Ptr
  market : Ptr
  ins : Ptr
  mint : Ptr
  auth : Ptr
  vault : Ptr
  source : Ptr
  token : Ptr
  pid : Ptr

def slots (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) : Slots :=
  ⟨accPtr p xs 0,accPtr p xs 1,accPtr p xs 2,accPtr p xs 3,accPtr p xs 4,
    accPtr p xs 5,accPtr p xs 6,accPtr p xs 7,accPtr p xs 8,OwnerPair.program p xs len⟩

def resolve (s : SvmState) (q : Slots) :=
  let k := s.mem q.auth
  if k == 1 then q.domain else if k == 2 then q.market else if k == 3 then q.ins
    else if k == 4 then q.mint else q.auth

def check (q : Slots) : SolanaM Unit := do
  TopUpInsurance.fixed q.g q.domain q.market q.ins
  remaining q.mint q.auth q.vault q.source q.token
  records q.domain q.market q.ins q.pid
  TopUpInsurance.assets q.mint q.vault q.source q.token

def identify (q : Slots) (a : Ptr) : SolanaM Unit := do
  TopUpInsurance.parents q.domain q.market q.mint q.pid
  TopUpInsurance.reserve q.market q.ins q.mint a q.vault q.pid
  TopUpInsurance.accounts q.g q.mint a q.vault q.source

abbrev move (q : Slots) (n : Ptr) :=
  transfer q.g q.market q.ins q.mint q.vault q.source q.token n

def route (q : Slots) (n count : Ptr) : SolanaM Unit := do
  check q
  let a ← MarketReserves.resolve q.auth q.domain q.market q.ins q.mint
  identify q a
  if count == 9 then move q n else excess q.token (count-9)

theorem parsed (h : BankObserved.Input s p xs len) (many : 9 ≤ xs.length) :
    parse p (OwnerPair.program p xs len) n (UInt64.ofNat xs.length) s =
      route (slots p xs len) n (UInt64.ofNat xs.length) s := by
  have first : Input.firstAccount p = accPtr p xs 0 := by
    unfold accPtr Input.firstAccount
    have offset : accOffsetNat xs 0 = 0 := by cases xs <;> rfl
    rw [offset]
    exact (UInt64.add_zero _).symm
  rw [TopUpInsurance.parse,first]
  rw [advance _ (h.wire.nextCursor_at (k := 0) (by omega))]
  rw [advance _ (h.wire.nextCursor_at (k := 1) (by omega))]
  rw [advance _ (h.wire.nextCursor_at (k := 2) (by omega))]
  rw [advance _ (h.wire.nextCursor_at (k := 3) (by omega))]
  rw [advance _ (h.wire.nextCursor_at (k := 4) (by omega))]
  rw [advance _ (h.wire.nextCursor_at (k := 5) (by omega))]
  rw [advance _ (h.wire.nextCursor_at (k := 6) (by omega))]
  rw [advance _ (h.wire.nextCursor_at (k := 7) (by omega))]
  simp only [route,check,identify,slots,GovernRole.assoc]

theorem extra (x count : Ptr) (s t : SvmState) : excess x count s ≠ .ok () t := by
  rw [excess]
  split
  · intro ok;cases ok
  next h =>
    intro ok
    simp only [bind_ok_iff] at ok
    obtain ⟨y,_,_,_,_,_,_,w,_,last⟩ := ok
    exact extra y (count-1) w t last
termination_by count.toNat
decreasing_by
  have h : count ≠ 0 := by assumption
  have nz : count.toNat ≠ 0 := fun e => h (UInt64.toNat_inj.mp (by rw [e]; rfl))
  have one : (1 : UInt64).toNat = 1 := rfl
  change (count - 1).toNat < count.toNat
  rw [UInt64.toNat_sub_of_le, one]
  · omega
  · exact UInt64.le_iff_toNat_le.mpr (by rw [one]; omega)

end Program.TopUpInsuranceWire
