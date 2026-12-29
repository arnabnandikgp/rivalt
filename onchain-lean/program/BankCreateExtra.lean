import BankCreateWire
import LeanSVM.Verify.ConstructiveCpiFwd

namespace Program.BankCreateExtra
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankCreateWire
variable {xs : List SerializedAccSpec} {op : Op}

theorem scan (x n : Ptr) (a b c : UInt8) (s t : SvmState) :
    CreateWire.extra x n a b c s ≠ .ok () t := by
  rw [CreateWire.extra]
  split
  · intro ok
    cases ok
  next h =>
    intro ok
    simp only [bind_ok_iff] at ok
    obtain ⟨y,_,_,_,_,_,_,w,_,last⟩ := ok
    exact scan y (n-1) a b c w t last
termination_by n.toNat
decreasing_by
  have h : n ≠ 0 := by assumption
  have nz : n.toNat ≠ 0 := fun e => h (UInt64.toNat_inj.mp (by rw [e]; rfl))
  have one : (1 : UInt64).toNat = 1 := rfl
  change (n - 1).toNat < n.toNat
  rw [UInt64.toNat_sub_of_le, one]
  · omega
  · exact UInt64.le_iff_toNat_le.mpr (by rw [one]; omega)

theorem impossible (x n len w : Ptr) (a b c : UInt8) (s t : SvmState) :
    CreateWire.stop x n len w a b c s ≠ .ok () t := by
  simp only [CreateWire.stop,ne_eq,bind_ok_iff,scan,and_false,exists_false,not_false_eq_true]

def Fits (xs : List SerializedAccSpec) (len : Ptr) (op : Op) :=
  xs.length = count op ∧ width op ≤ len.toNat

theorem gate (wire : ValidSerializedInput s p xs len) :
    (UInt64.ofNat xs.length = UInt64.ofNat (count op) ∧
      UInt64.ofNat (width op) ≤ len) ↔ Fits xs len op := by
  have c : (UInt64.ofNat (count op)).toNat = count op := by cases op <;> rfl
  have w : (UInt64.ofNat (width op)).toNat = width op := by cases op <;> rfl
  simp only [Fits,← UInt64.toNat_inj,UInt64.le_iff_toNat_le,c,w,UInt64.toNat_ofNat',
    Nat.mod_eq_of_lt wire.lenLt64]

/-- Even a successful provisional creation cannot commit with surplus slots
or a truncated handler payload. -/
theorem surplus (wire : ValidSerializedInput s p xs len)
    (many : count op ≤ xs.length) (bad : ¬ Fits xs len op)
    (ok : step op p (UInt64.ofNat xs.length) len s = .ok () t) : False := by
  have no := mt (gate wire).mp bad
  cases op
  · change ¬ (UInt64.ofNat xs.length = 3 ∧ 8 ≤ len) at no
    rw [step,CreateWire.protocol,SetupDispatch.advance _ (wire.parse3_valid many)] at ok
    simp only [Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,ge_iff_le,no,ite_false,
      Create.prepareProtocol,bind_ok_iff,impossible,and_false,exists_false] at ok
  · change ¬ (UInt64.ofNat xs.length = 4 ∧ 13 ≤ len) at no
    rw [step,CreateWire.margin,SetupDispatch.advance _ (wire.parse4_valid many)] at ok
    simp only [Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,ge_iff_le,no,ite_false,
      Create.prepareMargin,bind_ok_iff,impossible,and_false,exists_false] at ok
  · change ¬ (UInt64.ofNat xs.length = 5 ∧ 10 ≤ len) at no
    rw [step,CreateWire.isolated,SetupDispatch.advance _ (wire.parse5_valid many)] at ok
    simp only [Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,ge_iff_le,no,ite_false,
      Create.prepareIsolated,bind_ok_iff,impossible,and_false,exists_false] at ok
  · change ¬ (UInt64.ofNat xs.length = 5 ∧ 26 ≤ len) at no
    rw [step,CreateWire.layout,SetupDispatch.advance _ (wire.parse5_valid many)] at ok
    simp only [Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,ge_iff_le,no,ite_false,
      Create.prepareLayout,bind_ok_iff,impossible,and_false,exists_false] at ok
  · change ¬ (UInt64.ofNat xs.length = 5 ∧ 40 ≤ len) at no
    rw [step,CreateWire.signing,SetupDispatch.advance _ (wire.parse5_valid many)] at ok
    simp only [Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,ge_iff_le,no,ite_false,
      Create.prepareSigning,bind_ok_iff,impossible,and_false,exists_false] at ok
  · change ¬ (UInt64.ofNat xs.length = 6 ∧ 49 ≤ len) at no
    rw [step,CreateWire.grant,SetupDispatch.advance _ (wire.parse6_valid many)] at ok
    simp only [Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,ge_iff_le,no,ite_false,
      Create.prepareGrant,bind_ok_iff,impossible,and_false,exists_false] at ok
  · change ¬ (UInt64.ofNat xs.length = 6 ∧ 13 ≤ len) at no
    rw [step,CreateWire.listing,SetupDispatch.advance _ (wire.parse6_valid many)] at ok
    simp only [Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,ge_iff_le,no,ite_false,
      Create.prepareListing,bind_ok_iff,impossible,and_false,exists_false] at ok
  · change ¬ (UInt64.ofNat xs.length = 9 ∧ 10 ≤ len) at no
    rw [step,CreateWire.domain,SetupDispatch.advance _ (ConstructiveCpiFwd.parse9_valid wire many)] at ok
    simp only [Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,ge_iff_le,no,ite_false,
      Create.prepareDomain,bind_ok_iff,impossible,and_false,exists_false] at ok

theorem required (h : BankObserved.Input s p xs len) (tag : Selector s p xs len op)
    (ok : CreateWire.entry p s = .ok () t) : Fits xs len op := by
  rw [BankCreateWire.decode h tag] at ok
  split at ok
  next many =>
    split at ok
    next _ => exact Classical.byContradiction fun bad => surplus h.wire many bad ok
    contradiction
  contradiction

theorem refused (h : BankObserved.Input s p xs len) (tag : Selector s p xs len op)
    (bad : ¬ Fits xs len op) :
    ∃ code scratch, CreateWire.entry p s = .err code scratch ∧
      OwnerReceipt.visible s (CreateWire.entry p s) = s := by
  apply BankShape.rollback
  rintro ⟨_,ok⟩
  exact bad (required h tag ok)

end Program.BankCreateExtra
