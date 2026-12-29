import BankOwner
import BankExit
import BankAlias
import BankFault

namespace Program.BankOwnerNames
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankPair BankWire BankCalls
variable {xs : List SerializedAccSpec} {r : Runtime} {keys : Nat → Key}
    {addr dst : SerializedAccSpec} {sender margin result : Raw}
    (env : BankOwner.Environment s p xs len r) (serial : BankAlias.Canonical xs keys)
    (size : 8 ≤ len) (tag : (message s p xs len).take 8 = OwnerRetire.closeTag)

theorem originals : BankOriginal.Unique [addr,dst] ↔ addr.isDup = false ∧ dst.isDup = false := by
  constructor
  · intro h; exact ⟨h 0 (by simp),h 1 (by simp)⟩
  · rintro ⟨first,second⟩ i hi
    match i with
    | 0 => exact first
    | 1 => exact second
    | _+2 => simp at hi;omega

theorem names (canonical : BankAlias.Canonical [addr,dst] keys) :
    (addr.isDup = false ∧ dst.isDup = false) ↔ keys 0 ≠ keys 1 := by
  rw [← originals,BankAlias.distinct canonical]
  constructor
  · intro h;exact h 1 (by simp) 0 (by simp)
  intro ne i hi j lt
  have n : i < 2 := hi
  have one : i = 1 := by omega
  have zero : j = 0 := by omega
  rw [one,zero]
  exact ne

theorem accounts (canonical : BankAlias.Canonical [addr,dst] keys) (diff : keys 0 ≠ keys 1) :
    (first s p addr dst).account.key = keys 0 ∧ (second s p addr dst).account.key = keys 1 := by
  have orig := (names canonical).mpr diff
  exact ⟨canonical.named 0 (by simp) orig.1,canonical.named 1 (by simp) orig.2⟩

theorem balance {i : Nat} (wire : ValidSerializedInput s p xs len)
    (slot : xs[i]? = some addr) (orig : addr.isDup = false) :
    s.readU64 (accPtr p xs i+ABI.accLamportsOffset) = addr.lamports := by
  have h := (BankLayout.slot wire slot orig).1
  rw [ValidAccSlot,ite_eq_right (by simp [orig])] at h
  exact h.2.2.2.2.2.2.1

theorem balances (wire : ValidSerializedInput s p [addr,dst] len)
    (orig : addr.isDup = false ∧ dst.isDup = false) :
    s.readU64 (accPtr p [addr,dst] 0+ABI.accLamportsOffset) = addr.lamports ∧
    s.readU64 (accPtr p [addr,dst] 1+ABI.accLamportsOffset) = dst.lamports :=
  ⟨balance wire (i := 0) rfl orig.1,
   balance wire (i := 1) rfl orig.2⟩

end Program.BankOwnerNames
