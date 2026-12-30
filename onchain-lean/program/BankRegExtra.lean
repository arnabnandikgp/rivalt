import BankRegWire

namespace Program.BankRegExtra
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankRegWire
variable {xs : List SerializedAccSpec} {op : Op}

theorem scan (x d n : Ptr) (parent : Bool) (s t : SvmState) :
    RegisterWire.extra x d n parent s ≠ .ok () t := by
  rw [RegisterWire.extra]
  split
  · intro ok
    cases ok
  next h =>
    intro ok
    simp only [bind_ok_iff] at ok
    obtain ⟨y,_,_,_,_,_,_,w,_,last⟩ := ok
    exact scan y d (n-1) parent w t last
termination_by n.toNat
decreasing_by
  have h : n ≠ 0 := by assumption
  have nz : n.toNat ≠ 0 := fun e => h (UInt64.toNat_inj.mp (by rw [e]; rfl))
  have one : (1 : UInt64).toNat = 1 := rfl
  change (n - 1).toNat < n.toNat
  rw [UInt64.toNat_sub_of_le, one]
  · omega
  · exact UInt64.le_iff_toNat_le.mpr (by rw [one]; omega)

/-- Even a successful provisional creation cannot commit with surplus slots. -/
theorem surplus (wire : ValidSerializedInput s p xs len)
    (many : count op ≤ xs.length) (bad : xs.length ≠ count op)
    (ok : step op p (UInt64.ofNat xs.length) s = .ok () t) : False := by
  have no : UInt64.ofNat xs.length ≠ UInt64.ofNat (count op) := by
    have c : (UInt64.ofNat (count op)).toNat = count op := by cases op <;> rfl
    intro eq
    have h := congrArg UInt64.toNat eq
    rw [c,UInt64.toNat_ofNat',Nat.mod_eq_of_lt wire.lenLt64] at h
    exact bad h
  cases op
  · change UInt64.ofNat xs.length ≠ 4 at no
    rw [step,RegisterWire.root,SetupDispatch.advance _ (wire.parse4_valid many)] at ok
    simp only [beq_iff_eq,no,ite_false,Register.prepareRoot,bind_ok_iff,scan,
      and_false,exists_false] at ok
  · change UInt64.ofNat xs.length ≠ 4 at no
    rw [step,RegisterWire.child,SetupDispatch.advance _ (wire.parse4_valid many)] at ok
    simp only [beq_iff_eq,no,ite_false,Register.prepareChild,bind_ok_iff,scan,
      and_false,exists_false] at ok
  · change UInt64.ofNat xs.length ≠ 4 at no
    rw [step,RegisterWire.page,SetupDispatch.advance _ (wire.parse4_valid many)] at ok
    simp only [beq_iff_eq,no,ite_false,Register.preparePage,bind_ok_iff,scan,
      and_false,exists_false] at ok
  · change UInt64.ofNat xs.length ≠ 4 at no
    rw [step,RegisterWire.cross,SetupDispatch.advance _ (wire.parse4_valid many)] at ok
    simp only [beq_iff_eq,no,ite_false,bind_ok_iff,scan,
      and_false,exists_false] at ok
  · change UInt64.ofNat xs.length ≠ 5 at no
    rw [step,RegisterWire.residual,SetupDispatch.advance _ (wire.parse5_valid many)] at ok
    simp only [beq_iff_eq,no,ite_false,Register.prepareResidual,bind_ok_iff,scan,
      and_false,exists_false] at ok
  · change UInt64.ofNat xs.length ≠ 6 at no
    rw [step,RegisterWire.position,SetupDispatch.advance _ (wire.parse6_valid many)] at ok
    simp only [beq_iff_eq,no,ite_false,bind_ok_iff,scan,
      and_false,exists_false] at ok

def Fits (xs : List SerializedAccSpec) (len : Ptr) (op : Op) :=
  xs.length = count op ∧ width op ≤ len.toNat

theorem required (h : BankObserved.Input s p xs len) (tag : Selector s p xs len op)
    (ok : RegisterWire.entry p s = .ok () t) : Fits xs len op := by
  rw [BankRegWire.decode h tag] at ok
  split at ok
  next many =>
    split at ok
    next wide => exact ⟨Classical.byContradiction fun bad => surplus h.wire many bad ok,wide⟩
    contradiction
  contradiction

theorem refused (h : BankObserved.Input s p xs len) (tag : Selector s p xs len op)
    (bad : ¬ Fits xs len op) :
    ∃ code scratch, RegisterWire.entry p s = .err code scratch ∧
      OwnerReceipt.visible s (RegisterWire.entry p s) = s := by
  apply BankShape.rollback
  rintro ⟨_,ok⟩
  exact bad (required h tag ok)

end Program.BankRegExtra
