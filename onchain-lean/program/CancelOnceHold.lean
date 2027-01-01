import CancelOnceRead

namespace Program.CancelOnceHold
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open CancelEntryReached (Reached)
variable {s t u w : SvmState} {p len height tail : Ptr} {xs : List SerializedAccSpec}
variable {e : Governance.Env}
variable {i : Ptr} {packed : Bool}
open CancelIsolatedBank (position)
variable {z post : SvmState} {ctx : Ptr}
variable {used : List Key}
variable {d y : SvmState} {g : Nat}
open CancelSealPage (data)
open CancelRenewPosted (charge)
open CancelMovementSlot (changed count)
open CancelSealFull (Receipt)
variable {ip old : Raw} {a amount : Ptr}
open Venue.Release (leg)
open CancelFinishInput (row)
open IndividualRead (terms)
open RestingBalance (held)
open CancelRenewSigned (Required)
open CancelOnceRead (readback)
variable {supply : RiskWire.Keys} {corrected : Bool}

/-- The slot begins 53 bytes into the isolated position. The generation
at slot offset 76 belongs to the preserved prefix. -/
theorem heldAfter (im : BytesAt s a ip.data) (size : ip.data.length = 157)
    (ok : CancelSlot.change (a+53) amount s = .ok () t) :
    let dst := changed ip amount
    word dst 129 = word ip 129 ∧ (word dst 137).toNat + amount.toNat = (word ip 137).toNat := by
  have high := im.fits
  have add : (a+53).toNat = a.toNat+53 := u64_add_ofNat_toNat_noWrap (k:=53) (by omega)
  have step := CancelSlotResult.stored (by omega) ok
  have data := (CancelMovementSlot.slot im size ok).1.data
  have sz := (CancelMovementSlot.preserved size amount).1
  have gen := step.generation
  have debit := step.released
  rw [UInt64.add_assoc] at gen debit
  change t.readU64 (a+129) = s.readU64 (a+129) at gen
  change (t.readU64 (a+137)).toNat + amount.toNat = (s.readU64 (a+137)).toNat at debit
  have first : t.readU64 (a+129) = word (changed ip amount) 129 := OwnerRead.wordAt data 129 (by omega)
  have last : t.readU64 (a+137) = word (changed ip amount) 137 := OwnerRead.wordAt data 137 (by omega)
  rw [first,show s.readU64 (a+129) = word ip 129 from OwnerRead.wordAt im 129 (by omega)] at gen
  rw [last,show s.readU64 (a+137) = word ip 137 from OwnerRead.wordAt im 137 (by omega)] at debit
  exact ⟨gen,debit⟩

structure Released (ip dst old : Raw) : Prop where
  generation : word dst 129 = word ip 129
  countDrop : count dst + 1 = count ip
  amount : (word dst 137).toNat + held old (terms old) = (word ip 137).toNat
  legSame : leg dst = leg ip
  funded : word dst 45 = word ip 45
  fraction : word dst 149 = word ip 149

theorem released (got : Reached s t u p len height tail xs e packed)
    (rule : Required s p len i xs e supply corrected packed)
    (receipt : Receipt s post p len ctx i xs e packed used) :
    Released (position s p xs i) (position post p xs i) (row s p len xs packed) := by
  obtain ⟨w,d,z,y,g,h,move,bump,out,_,start⟩ := receipt.stages
  have before := h.context.movement.source
  have step := h.context.movement.change
  obtain ⟨gen,amt⟩ := heldAfter before.data before.size step
  have bound := rule.1.2.2.1.1.2.2
  have debit : (charge s p len xs packed).toNat =
      held (row s p len xs packed) (terms (row s p len xs packed)) := by
    have lim := (CancelFinishAmount.total (position s p xs i)).toNat_lt
    rw [charge,CancelCrossReleaseRule.debit,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
  have n := CancelOnceRead.current h start move got bump out
  rw [readback h start move got bump out] at n ⊢
  obtain ⟨_,legEq,funded,frac⟩ := CancelMovementSlot.preserved h.edit.width (charge s p len xs packed)
  exact ⟨gen,n,by rw [← debit];exact amt,legEq,funded,frac⟩

end Program.CancelOnceHold
