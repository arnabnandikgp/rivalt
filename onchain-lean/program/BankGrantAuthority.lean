import BankGrantCodes
import BankCancellation

namespace Program.BankGrantAuthority
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankWire BankPair BankCalls BankWirePair BankWireSupport BankOwnerNames BankMandate
variable {xs : List SerializedAccSpec} {r : Runtime} {keys : Nat → Key}
    {a d : SerializedAccSpec} (env : BankOwner.Environment s p xs len r)
    (serial : BankAlias.Canonical xs keys)
    (size : 8 ≤ len) (tag : (message s p xs len).take 8 = OwnerGrant.tag)
open BankGrantReceipt BankUse
variable (out : Effect s t p a d len r)
include out

/- Only the authority projection is used here. A later instruction
still has to satisfy its own authorization and financial conditions. -/
theorem replacement :
    let m := second s p a d
    let next := second t p a d
    let v := decodeAt (args s p [a,d] len) 8
    legitimate v m (clock s).time ∧
    (∀ who time bit, ¬ BankScope.current next (word m 101) who time bit) ∧
    (∀ seq who time bit, BankScope.current next seq who time bit ↔
      seq.toNat = (word m 101).toNat+1 ∧ active v who time bit) ∧
    (∀ who time bit, permitted next who time bit = true ↔
      who = key m 42 ∨ active v who time bit) ∧
    (∀ who time, active v who time 8 → byte m 79 = 1) := by
  have legitimate := (BankPolicy.granting.mp ⟨_,out.output⟩).2.1
  have committed := out.changed
  have stored := BankScope.replaced (m := second s p a d) (out := second t p a d)
    (ix := args s p [a,d] len) committed.revision committed.copied
  exact ⟨legitimate,stored.1,stored.2,fun _ _ _ => BankGrantUse.authority committed,
      fun _ _ use => maker legitimate use⟩

theorem revoked {who : Key} {time : Int}
    (other : who ≠ key (second s p a d) 42)
    (off : BankCurrent.Lapsed (decodeAt (args s p [a,d] len) 8) who time) :
    ∀ bit, permitted (second t p a d) who time bit = false := by
  intro bit
  apply Bool.eq_false_iff.mpr
  intro yes
  have active := ((BankGrantUse.authority out.changed).mp yes).resolve_left other
  apply absurd active
  apply disabled
  rcases off with zero | late | different
  · exact .inl zero
  · exact .inr (.inl late)
  exact .inr (.inr (.inl different))

theorem cancellation {who : Key} {time : Int}
    (trader : byte (second s p a d) 79 = 0) (other : who ≠ key (second s p a d) 42) :
    let v := decodeAt (args s p [a,d] len) 8
    (BankCancellation.direct (second t p a d) who time = true ↔ active v who time 2) ∧
    (BankUse.openOrder (second t p a d) who time = true ↔ active v who time 1) := by
  simp only [BankCancellation.current out.changed,BankGrantUse.standing out.changed,
    trader,other,false_or,true_and,iff_self,and_self]

end Program.BankGrantAuthority
