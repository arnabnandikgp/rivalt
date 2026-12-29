import BankGovSigned

namespace Program.BankGovSpec
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankWire BankGovWire BankGovSigned BankTable
variable {xs : List SerializedAccSpec} {e : Governance.Env} {keys : Nat → Key}
    {ix : Bytes} {arity size : UInt64}

/-- The four public wire contracts, independent of the entry's word comparisons. -/
def Selected (ix : Bytes) (arity size : UInt64) :=
  (ix.take 8 = [36,223,162,98,168,209,75,151] ∧ arity = 4 ∧ size = 16) ∨
  (ix.take 8 = [101,175,83,107,200,141,155,182] ∧ arity = 5 ∧ size = 17) ∨
  (ix.take 8 = [235,252,189,200,118,201,5,252] ∧ arity = 5 ∧ size = 52) ∨
  (ix.take 8 = [82,251,31,123,11,149,198,159] ∧ arity = 6 ∧ size = 18)

theorem payload (op : Selected ix arity size) :
    GovernArgs.arguments ix = ix.take size.toNat := by
  unfold GovernArgs.arguments
  rcases op with ⟨tag,rfl,rfl⟩|⟨tag,rfl,rfl⟩|⟨tag,rfl,rfl⟩|⟨tag,rfl,rfl⟩ <;> rw [tag] <;> rfl

theorem decoded (im : BytesAt s p ix) (op : Selected ix arity size) :
    8 ≤ ix.length ∧ GovernWire.count (s.readU64 p) = arity ∧ GovernWire.width (s.readU64 p) = size := by
  have bound : 8 ≤ ix.length := by
    rcases op with ⟨tag,_⟩|⟨tag,_⟩|⟨tag,_⟩|⟨tag,_⟩
    all_goals
      have eq := congrArg List.length tag
      simp only [List.length_take,List.length_cons,List.length_nil] at eq
      omega
  refine ⟨bound,?_⟩
  rcases op with ⟨tag,rfl,rfl⟩|⟨tag,rfl,rfl⟩|⟨tag,rfl,rfl⟩|⟨tag,rfl,rfl⟩
  · rw [(AccountImage.tagEq im bound 0x974bd1a862a2df24).mpr tag]
    exact ⟨rfl,rfl⟩
  · rw [(AccountImage.tagEq im bound 0xb69b8dc86b53af65).mpr tag]
    exact ⟨rfl,rfl⟩
  · rw [(AccountImage.tagEq im bound 0xfc05c976c8bdfceb).mpr tag]
    exact ⟨rfl,rfl⟩
  · rw [(AccountImage.tagEq im bound 0x9fc6950b7b1ffb52).mpr tag]
    exact ⟨rfl,rfl⟩

variable (op : Selected (message s p xs len) arity size)
include op

theorem ordered (h : BankObserved.Input s p xs len) :
    GovernWire.entry p s =
      if xs.length < arity.toNat then .err Err.notEnoughAccountKeys s
      else if len.toNat < size.toNat then
        GovernWire.reject p (OwnerPair.program p xs len) arity Err.invalidInstructionData s
      else if xs.length = arity.toNat then Govern.entry p s
      else GovernWire.reject p (OwnerPair.program p xs len) arity 6000 s := by
  obtain ⟨n,slots,bytes⟩ := decoded (BankLayout.instruction h.wire h.low).2.1 op
  rw [message,length] at n
  have wide : 8 ≤ len := UInt64.le_iff_toNat_le.mpr n
  rw [route h.wire,fault,layout,ite_eq_left wide,slots,bytes]
  simp only [denied,wide,true_and,slots,UInt64.le_iff_toNat_le,← UInt64.toNat_inj,
    UInt64.toNat_ofNat',Nat.mod_eq_of_lt h.wire.lenLt64]
  by_cases short : xs.length < arity.toNat
  · simp only [Nat.not_le.mpr short,short,ite_false,ite_true]
  simp only [Nat.le_of_not_gt short,short,ite_true,ite_false]
  by_cases small : len.toNat < size.toNat
  · rw [ite_eq_right (Nat.not_le.mpr small),ite_eq_left small]
  rw [ite_eq_left (Nat.le_of_not_gt small),ite_eq_right small]
  by_cases exactCount : xs.length = arity.toNat <;> simp only [exactCount,ite_true,ite_false]

def Allowed (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len size : Ptr)
    (e : Governance.Env) (keys : Nat → Key) :=
  BankAlias.Distinct keys xs.length ∧
    ∃ out, GovernContract.Contract e ((message s p xs len).take size.toNat) (records s p xs) out

variable (runtime : BankServices.RuntimeInput s p xs len e) (serial : BankAlias.Canonical xs keys)
include runtime serial

theorem refused : ¬ Allowed s p xs len size e keys ↔ Refused s p := by
  unfold Allowed
  rw [← payload op]
  exact BankGovSigned.refused runtime serial

theorem complete :
    (Allowed s p xs len size e keys ↔
      ∃ t, GovernWire.entry p s = .ok () t ∧ Effect s t p xs len e keys) ∧
    (¬ Allowed s p xs len size e keys ↔ Refused s p) := by
  unfold Allowed
  rw [← payload op]
  exact BankGovSigned.complete runtime serial

end Program.BankGovSpec
