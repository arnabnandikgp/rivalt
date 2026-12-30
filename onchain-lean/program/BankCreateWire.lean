import CreateWire
import BankRegWire
import BankObserved
import SetupDispatch

namespace Program.BankCreateWire
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankWire
open SetupDispatch (advance)
variable {xs : List SerializedAccSpec}

/-- The count and width depend exclusively on the signed selector. -/
inductive Op where
  | protocol | margin | isolated | layout | signing | grant | listing | domain

def word : Op → Ptr
  | .protocol => 0x5bca92866afce9bc
  | .margin => 0x4403c0a468489b13
  | .isolated => 0x946ec909e75b83c8
  | .layout => 0x54227b0d47555301
  | .signing => 0xd57e4b4233a2533e
  | .grant => 0xfdec21520f80eada
  | .listing => 0x204371be35035da1
  | .domain => 0xa5dbea3ff765b77c

def count : Op → Nat
  | .protocol => 3
  | .margin => 4
  | .isolated => 5
  | .layout => 5
  | .signing => 5
  | .grant => 6
  | .listing => 6
  | .domain => 9

def contextWidth : Op → Nat
  | .protocol => 8
  | .margin => 13
  | .isolated => 10
  | .layout => 8
  | .signing => 8
  | .grant => 41
  | .listing => 12
  | .domain => 10

def width : Op → Nat
  | .protocol => 8
  | .margin => 13
  | .isolated => 10
  | .layout => 26
  | .signing => 40
  | .grant => 49
  | .listing => 13
  | .domain => 10

def step : Op → Ptr → Ptr → Ptr → SolanaM Unit
  | .protocol => CreateWire.protocol
  | .margin => CreateWire.margin
  | .isolated => CreateWire.isolated
  | .layout => CreateWire.layout
  | .signing => CreateWire.signing
  | .grant => CreateWire.grant
  | .listing => CreateWire.listing
  | .domain => CreateWire.domain

def choose (p n len tag : Ptr) : SolanaM Unit :=
  if tag == 0x5bca92866afce9bc then do
    SolanaM.require (n >= 3) Err.notEnoughAccountKeys
    SolanaM.require (len >= 8) Err.invalidInstructionData
    CreateWire.protocol p n len
  else if tag == 0x4403c0a468489b13 then do
    SolanaM.require (n >= 4) Err.notEnoughAccountKeys
    SolanaM.require (len >= 13) Err.invalidInstructionData
    CreateWire.margin p n len
  else if tag == 0x946ec909e75b83c8 then do
    SolanaM.require (n >= 5) Err.notEnoughAccountKeys
    SolanaM.require (len >= 10) Err.invalidInstructionData
    CreateWire.isolated p n len
  else if tag == 0x54227b0d47555301 then do
    SolanaM.require (n >= 5) Err.notEnoughAccountKeys
    SolanaM.require (len >= 8) Err.invalidInstructionData
    CreateWire.layout p n len
  else if tag == 0xd57e4b4233a2533e then do
    SolanaM.require (n >= 5) Err.notEnoughAccountKeys
    SolanaM.require (len >= 8) Err.invalidInstructionData
    CreateWire.signing p n len
  else if tag == 0xfdec21520f80eada then do
    SolanaM.require (n >= 6) Err.notEnoughAccountKeys
    SolanaM.require (len >= 41) Err.invalidInstructionData
    CreateWire.grant p n len
  else if tag == 0x204371be35035da1 then do
    SolanaM.require (n >= 6) Err.notEnoughAccountKeys
    SolanaM.require (len >= 12) Err.invalidInstructionData
    CreateWire.listing p n len
  else do
    SolanaM.require (tag == 0xa5dbea3ff765b77c) Err.invalidInstructionData
    SolanaM.require (n >= 9) Err.notEnoughAccountKeys
    SolanaM.require (len >= 10) Err.invalidInstructionData
    CreateWire.domain p n len

theorem route (wire : ValidSerializedInput s p xs len) (wide : 8 ≤ len) :
    CreateWire.entry p s = choose p (UInt64.ofNat xs.length) len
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
  unfold CreateWire.entry
  rw [advance _ num,first,advance _ after,advance _ size,advance _ allow]
  rw [advance _ read]
  rfl

theorem selected (op : Op) (p n len : Ptr) (s : SvmState) :
    choose p n len (word op) s =
      if UInt64.ofNat (count op) ≤ n then
        if UInt64.ofNat (contextWidth op) ≤ len then step op p n len s
        else .err Err.invalidInstructionData s
      else .err Err.notEnoughAccountKeys s := by
  cases op
  · exact BankRegWire.gate s n 3 8 len (CreateWire.protocol p n len)
  · exact BankRegWire.gate s n 4 13 len (CreateWire.margin p n len)
  · exact BankRegWire.gate s n 5 10 len (CreateWire.isolated p n len)
  · exact BankRegWire.gate s n 5 8 len (CreateWire.layout p n len)
  · exact BankRegWire.gate s n 5 8 len (CreateWire.signing p n len)
  · exact BankRegWire.gate s n 6 41 len (CreateWire.grant p n len)
  · exact BankRegWire.gate s n 6 12 len (CreateWire.listing p n len)
  · rw [choose,ite_eq_right (by decide),
      ite_eq_right (by decide),
      ite_eq_right (by decide),
      ite_eq_right (by decide),
      ite_eq_right (by decide),
      ite_eq_right (by decide),
      ite_eq_right (by decide)]
    have good : SolanaM.require (word .domain == 0xa5dbea3ff765b77c)
        Err.invalidInstructionData s = .ok () s := rfl
    rw [advance _ good]
    exact BankRegWire.gate s n 9 10 len (CreateWire.domain p n len)

def Selector (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (op : Op) :=
  (message s p xs len).take 8 = encode 8 (word op).toNat

theorem argument {op : Op} (tag : Selector s p xs len op) :
    8 ≤ len.toNat ∧ Creation.arguments (message s p xs len) = (message s p xs len).take (width op) := by
  unfold Selector at tag
  have size : (message s p xs len).length = len.toNat := BankWire.length ..
  have eq := congrArg List.length tag
  rw [List.length_take,Wire.width] at eq
  refine ⟨by omega,?_⟩
  unfold Creation.arguments Creation.shape
  rw [tag]
  cases op <;> rfl

theorem decode {op : Op} (h : BankObserved.Input s p xs len) (tag : Selector s p xs len op) :
    CreateWire.entry p s =
      if count op ≤ xs.length then
        if contextWidth op ≤ len.toNat then step op p (UInt64.ofNat xs.length) len s
        else .err Err.invalidInstructionData s
      else .err Err.notEnoughAccountKeys s := by
  have wide := (argument tag).1
  have size : (message s p xs len).length = len.toNat := BankWire.length ..
  have value : s.readU64 (OwnerPair.message p xs) = word op :=
    (AccountImage.tagEq (BankLayout.instruction h.wire h.low).2.1 (by omega) _).mpr tag
  rw [route h.wire (UInt64.le_iff_toNat_le.mpr wide),value,selected]
  have c : (UInt64.ofNat (count op)).toNat = count op := by cases op <;> rfl
  have w : (UInt64.ofNat (contextWidth op)).toNat = contextWidth op := by cases op <;> rfl
  simp only [UInt64.le_iff_toNat_le,c,w,UInt64.toNat_ofNat',Nat.mod_eq_of_lt h.wire.lenLt64]

end Program.BankCreateWire
