import BankCreationTrial

namespace Program.BankCreationOrder
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankTable BankAuthority BankSetupSpace CreateBank
open BankCreateWire BankCreateExtra BankCreateRoute
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key} {i j : Nat}

open BankCreationTrial
variable {op : Op} {code : Ptr} {post : SvmState}

theorem order (wire : BankObserved.Input s p xs len) (many : BankCreateWire.count op ≤ xs.length)
    (bad : ¬ Fits xs len op) :
    step op p (UInt64.ofNat xs.length) len s = run p xs len op s := by
  have no := mt (gate wire.wire).mp bad
  unfold Fits at bad
  cases op
  · change ¬ (UInt64.ofNat xs.length = 3 ∧ 8 ≤ len) at no
    rw [step,CreateWire.protocol,SetupDispatch.advance _ (wire.wire.parse3_valid many)]
    simp only [Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,ge_iff_le,no,ite_false,
      BankCreationTrial.run,ite_eq_right bad,BankCreationTrial.surplus,trial,BankProtocolTrial.trial,CreateProtocol.setup,GovernRole.assoc,CreateInvoke.pureBind]
    rfl
  · change ¬ (UInt64.ofNat xs.length = 4 ∧ 13 ≤ len) at no
    rw [step,CreateWire.margin,SetupDispatch.advance _ (wire.wire.parse4_valid many)]
    simp only [Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,ge_iff_le,no,ite_false,
      BankCreationTrial.run,ite_eq_right bad,BankCreationTrial.surplus,trial,CreateMargin.setup,GovernRole.assoc,CreateInvoke.pureBind]
    rfl
  · change ¬ (UInt64.ofNat xs.length = 5 ∧ 10 ≤ len) at no
    rw [step,CreateWire.isolated,SetupDispatch.advance _ (wire.wire.parse5_valid many)]
    simp only [Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,ge_iff_le,no,ite_false,
      BankCreationTrial.run,ite_eq_right bad,BankCreationTrial.surplus,trial,CreateIso.setup,GovernRole.assoc,CreateInvoke.pureBind]
    rfl
  · change ¬ (UInt64.ofNat xs.length = 5 ∧ 26 ≤ len) at no
    rw [step,CreateWire.layout,SetupDispatch.advance _ (wire.wire.parse5_valid many)]
    simp only [Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,ge_iff_le,no,ite_false,
      BankCreationTrial.run,ite_eq_right bad,BankCreationTrial.surplus,trial,CreateLayout.setup,GovernRole.assoc,CreateInvoke.pureBind]
    rfl
  · change ¬ (UInt64.ofNat xs.length = 5 ∧ 40 ≤ len) at no
    rw [step,CreateWire.signing,SetupDispatch.advance _ (wire.wire.parse5_valid many)]
    simp only [Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,ge_iff_le,no,ite_false,
      BankCreationTrial.run,ite_eq_right bad,BankCreationTrial.surplus,trial,CreateSign.setup,GovernRole.assoc,CreateInvoke.pureBind]
    rfl
  · change ¬ (UInt64.ofNat xs.length = 6 ∧ 49 ≤ len) at no
    rw [step,CreateWire.grant,SetupDispatch.advance _ (wire.wire.parse6_valid many)]
    simp only [Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,ge_iff_le,no,ite_false,
      BankCreationTrial.run,ite_eq_right bad,BankCreationTrial.surplus,trial,CreateGrant.setup,CreateGrant.belongs,GovernRole.assoc,CreateInvoke.pureBind]
    rfl
  · change ¬ (UInt64.ofNat xs.length = 6 ∧ 13 ≤ len) at no
    rw [step,CreateWire.listing,SetupDispatch.advance _ (wire.wire.parse6_valid many)]
    simp only [Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,ge_iff_le,no,ite_false,
      BankCreationTrial.run,ite_eq_right bad,BankCreationTrial.surplus,trial,CreateList.setup,GovernRole.assoc,CreateInvoke.pureBind]
    rfl
  · change ¬ (UInt64.ofNat xs.length = 9 ∧ 10 ≤ len) at no
    rw [step,CreateWire.domain,SetupDispatch.advance _ (ConstructiveCpiFwd.parse9_valid wire.wire many)]
    simp only [Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,ge_iff_le,no,ite_false,
      BankCreationTrial.run,ite_eq_right bad,BankCreationTrial.surplus,trial,GovernRole.assoc,CreateInvoke.pureBind]
    rfl

theorem stop (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (op : Op) :
    (len.toNat < BankCreateWire.width op ∧ surplus p xs len op s = .err Err.invalidInstructionData s) ∨
    (BankCreateWire.width op ≤ len.toNat ∧
      (surplus p xs len op s = .err 2040 s ∨ surplus p xs len op s = .err 6000 s)) := by
  have eq := show (UInt64.ofNat (BankCreateWire.width op)).toNat = BankCreateWire.width op by cases op <;> rfl
  rw [← eq,← UInt64.lt_iff_toNat_lt,← UInt64.le_iff_toNat_le]
  cases op <;> simp only [BankCreationTrial.surplus] <;> exact BankCreateStopCode.rejected ..

end Program.BankCreationOrder
