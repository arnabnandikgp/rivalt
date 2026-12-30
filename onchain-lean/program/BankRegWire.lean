import RegisterWire
import BankObserved
import SetupDispatch

namespace Program.BankRegWire
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankWire
open SetupDispatch (advance)
variable {xs : List SerializedAccSpec}

/-- The count and width depend exclusively on the signed selector. -/
inductive Op where
  | root | child | page | cross | residual | position

def word : Op → Ptr
  | .root => 0x4177c7304478b8f5
  | .child => 0xff84350e102db036
  | .page => 0xc67afa5aa14a6114
  | .cross => 0x02acd4e5e0e401e7
  | .residual => 0x0328e865046217c2
  | .position => 0xbd9db49dfce6034f

def count : Op → Nat
  | .root => 4
  | .child => 4
  | .page => 4
  | .cross => 4
  | .residual => 5
  | .position => 6

def width : Op → Nat
  | .root => 11
  | .child => 17
  | .page => 16
  | .cross => 8
  | .residual => 8
  | .position => 8

def step : Op → Ptr → Ptr → SolanaM Unit
  | .root => RegisterWire.root
  | .child => RegisterWire.child
  | .page => RegisterWire.page
  | .cross => RegisterWire.cross
  | .residual => RegisterWire.residual
  | .position => RegisterWire.position

def choose (p n len tag : Ptr) : SolanaM Unit :=
  if tag == 0x4177c7304478b8f5 then do
    SolanaM.require (n >= 4) Err.notEnoughAccountKeys
    SolanaM.require (len >= 11) Err.invalidInstructionData
    RegisterWire.root p n
  else if tag == 0xff84350e102db036 then do
    SolanaM.require (n >= 4) Err.notEnoughAccountKeys
    SolanaM.require (len >= 17) Err.invalidInstructionData
    RegisterWire.child p n
  else if tag == 0xc67afa5aa14a6114 then do
    SolanaM.require (n >= 4) Err.notEnoughAccountKeys
    SolanaM.require (len >= 16) Err.invalidInstructionData
    RegisterWire.page p n
  else if tag == 0x02acd4e5e0e401e7 then do
    SolanaM.require (n >= 4) Err.notEnoughAccountKeys
    SolanaM.require (len >= 8) Err.invalidInstructionData
    RegisterWire.cross p n
  else if tag == 0x0328e865046217c2 then do
    SolanaM.require (n >= 5) Err.notEnoughAccountKeys
    SolanaM.require (len >= 8) Err.invalidInstructionData
    RegisterWire.residual p n
  else do
    SolanaM.require (tag == 0xbd9db49dfce6034f) Err.invalidInstructionData
    SolanaM.require (n >= 6) Err.notEnoughAccountKeys
    SolanaM.require (len >= 8) Err.invalidInstructionData
    RegisterWire.position p n

theorem route (wire : ValidSerializedInput s p xs len) (wide : 8 ≤ len) :
    RegisterWire.entry p s = choose p (UInt64.ofNat xs.length) len
      (s.readU64 (OwnerPair.message p xs)) s := by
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
  have allow : SolanaM.require (len >= 8) Err.invalidInstructionData s = .ok () s := by
    simp only [SolanaM.require,ge_iff_le,decide_eq_true wide,ite_true,SolanaM.pure]
  have read : rawLoadU64 (afterAccsPtr p xs+8) s =
      .ok (s.readU64 (OwnerPair.message p xs)) s := rfl
  unfold RegisterWire.entry
  rw [advance _ num,first,advance _ after,advance _ size,advance _ allow]
  rw [advance _ read]
  rfl

theorem gate (s : SvmState) (n a b len : Ptr) (k : SolanaM Unit) :
    (do
      SolanaM.require (n >= a) Err.notEnoughAccountKeys
      SolanaM.require (len >= b) Err.invalidInstructionData
      k) s =
      if a ≤ n then (if b ≤ len then k s else .err Err.invalidInstructionData s)
      else .err Err.notEnoughAccountKeys s := by
  simp only [Bind.bind,SolanaM.bind,SolanaM.require,ge_iff_le,decide_eq_true_eq]
  by_cases enough : a ≤ n <;> by_cases wide : b ≤ len <;>
    simp only [enough,wide,ite_true,ite_false,SolanaM.pure,SolanaM.fail]

theorem selected (op : Op) (p n len : Ptr) (s : SvmState) :
    choose p n len (word op) s =
      if UInt64.ofNat (count op) ≤ n then
        if UInt64.ofNat (width op) ≤ len then step op p n s
        else .err Err.invalidInstructionData s
      else .err Err.notEnoughAccountKeys s := by
  cases op
  · exact gate s n 4 11 len (RegisterWire.root p n)
  · exact gate s n 4 17 len (RegisterWire.child p n)
  · exact gate s n 4 16 len (RegisterWire.page p n)
  · exact gate s n 4 8 len (RegisterWire.cross p n)
  · exact gate s n 5 8 len (RegisterWire.residual p n)
  · rw [choose,ite_eq_right (by decide),ite_eq_right (by decide),ite_eq_right (by decide),
      ite_eq_right (by decide),ite_eq_right (by decide)]
    have good : SolanaM.require (word .position == 0xbd9db49dfce6034f)
        Err.invalidInstructionData s = .ok () s := rfl
    rw [advance _ good]
    exact gate s n 6 8 len (RegisterWire.position p n)

def Selector (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (op : Op) :=
  (message s p xs len).take 8 = encode 8 (word op).toNat

theorem argument {op : Op} (tag : Selector s p xs len op) :
    8 ≤ len.toNat ∧ Registry.arguments (message s p xs len) = (message s p xs len).take (width op) := by
  unfold Selector at tag
  have size : (message s p xs len).length = len.toNat := BankWire.length ..
  have eq := congrArg List.length tag
  rw [List.length_take,Wire.width] at eq
  refine ⟨by omega,?_⟩
  unfold Registry.arguments Registry.width
  rw [tag]
  cases op <;> rfl

theorem decode {op : Op} (h : BankObserved.Input s p xs len) (tag : Selector s p xs len op) :
    RegisterWire.entry p s =
      if count op ≤ xs.length then
        if width op ≤ len.toNat then step op p (UInt64.ofNat xs.length) s
        else .err Err.invalidInstructionData s
      else .err Err.notEnoughAccountKeys s := by
  have wide := (argument tag).1
  have size : (message s p xs len).length = len.toNat := BankWire.length ..
  have value : s.readU64 (OwnerPair.message p xs) = word op :=
    (AccountImage.tagEq (BankLayout.instruction h.wire h.low).2.1 (by omega) _).mpr tag
  rw [route h.wire (UInt64.le_iff_toNat_le.mpr wide),value,selected]
  have c : (UInt64.ofNat (count op)).toNat = count op := by cases op <;> rfl
  have w : (UInt64.ofNat (width op)).toNat = width op := by cases op <;> rfl
  simp only [UInt64.le_iff_toNat_le,c,w,UInt64.toNat_ofNat',Nat.mod_eq_of_lt h.wire.lenLt64]

end Program.BankRegWire
