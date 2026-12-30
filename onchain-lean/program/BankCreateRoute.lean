import BankCreateExtra

namespace Program.BankCreateRoute
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankCreateWire BankCreateExtra BankWire
variable {xs : List SerializedAccSpec} {op : Op}

def body (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (op : Op) : SolanaM Unit :=
  let atSlot := accPtr p xs
  let pid := OwnerPair.program p xs len
  let msg := OwnerPair.message p xs
  match op with
  | .protocol => Create.protocol (atSlot 0) (atSlot 1) (atSlot 2) pid
  | .margin => Create.margin (atSlot 0) (atSlot 1) (atSlot 2) (atSlot 3) pid msg
  | .isolated => Create.isolated (atSlot 0) (atSlot 1) (atSlot 2) (atSlot 3) (atSlot 4) pid msg
  | .layout => Create.layout (atSlot 0) (atSlot 1) (atSlot 2) (atSlot 3) (atSlot 4) pid msg
  | .signing => do
    Govern.authority (atSlot 0) (atSlot 1) (atSlot 2) pid
    Create.signing (atSlot 0) (atSlot 2) (atSlot 3) (atSlot 4) pid msg
  | .grant => do
    Govern.authority (atSlot 0) (atSlot 1) (atSlot 2) pid
    Create.grant (atSlot 0) (atSlot 2) (atSlot 3) (atSlot 4) (atSlot 5) pid msg
  | .listing => do
    Govern.authority (atSlot 0) (atSlot 1) (atSlot 2) pid
    Create.listing (atSlot 0) (atSlot 2) (atSlot 3) (atSlot 4) (atSlot 5) pid msg
  | .domain => Create.collateral (atSlot 0) (atSlot 1) (atSlot 2) (atSlot 3) (atSlot 4) (atSlot 5) (atSlot 6) (atSlot 7) (atSlot 8) pid msg

theorem route (h : BankObserved.Input s p xs len) (tag : Selector s p xs len op)
    (fits : Fits xs len op) :
    CreateWire.entry p s = body p xs len op s := by
  have many := Nat.le_of_eq fits.1.symm
  have early : contextWidth op ≤ width op := by cases op <;> decide
  have full := (gate h.wire).mpr fits
  rw [BankCreateWire.decode h tag,ite_eq_left many,ite_eq_left (Nat.le_trans early fits.2)]
  have count := full.1
  have size := full.2
  cases op
  · change UInt64.ofNat xs.length = 3 at count
    change 8 ≤ len at size
    rw [step,CreateWire.protocol,SetupDispatch.advance _ (h.wire.parse3_valid many)]
    simp only [Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,ge_iff_le,count,size,and_self,ite_true]
    rfl
  · change UInt64.ofNat xs.length = 4 at count
    change 13 ≤ len at size
    rw [step,CreateWire.margin,SetupDispatch.advance _ (h.wire.parse4_valid many)]
    simp only [Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,ge_iff_le,count,size,and_self,ite_true]
    rfl
  · change UInt64.ofNat xs.length = 5 at count
    change 10 ≤ len at size
    rw [step,CreateWire.isolated,SetupDispatch.advance _ (h.wire.parse5_valid many)]
    simp only [Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,ge_iff_le,count,size,and_self,ite_true]
    rfl
  · change UInt64.ofNat xs.length = 5 at count
    change 26 ≤ len at size
    rw [step,CreateWire.layout,SetupDispatch.advance _ (h.wire.parse5_valid many)]
    simp only [Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,ge_iff_le,count,size,and_self,ite_true]
    rfl
  · change UInt64.ofNat xs.length = 5 at count
    change 40 ≤ len at size
    rw [step,CreateWire.signing,SetupDispatch.advance _ (h.wire.parse5_valid many)]
    simp only [Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,ge_iff_le,count,size,and_self,ite_true]
    rfl
  · change UInt64.ofNat xs.length = 6 at count
    change 49 ≤ len at size
    rw [step,CreateWire.grant,SetupDispatch.advance _ (h.wire.parse6_valid many)]
    simp only [Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,ge_iff_le,count,size,and_self,ite_true]
    rfl
  · change UInt64.ofNat xs.length = 6 at count
    change 13 ≤ len at size
    rw [step,CreateWire.listing,SetupDispatch.advance _ (h.wire.parse6_valid many)]
    simp only [Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,ge_iff_le,count,size,and_self,ite_true]
    rfl
  · change UInt64.ofNat xs.length = 9 at count
    change 10 ≤ len at size
    rw [step,CreateWire.domain,SetupDispatch.advance _ (ConstructiveCpiFwd.parse9_valid h.wire many)]
    simp only [Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,ge_iff_le,count,size,and_self,ite_true]
    rfl

def Routed (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (op : Op) :=
  Fits xs len op ∧ GovernProof.Success (body p xs len op s)

theorem iff_body (h : BankObserved.Input s p xs len) (tag : Selector s p xs len op) :
    GovernProof.Success (CreateWire.entry p s) ↔ Routed s p xs len op := by
  constructor
  · rintro ⟨post,ok⟩
    have fits := required h tag ok
    rw [route h tag fits] at ok
    exact ⟨fits,post,ok⟩
  · rintro ⟨fits,ok⟩
    rw [route h tag fits]
    exact ok

end Program.BankCreateRoute
