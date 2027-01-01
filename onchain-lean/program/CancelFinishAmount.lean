import CancelFinishBranch

namespace Program.CancelFinishAmount
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open CancelGateInput (slots rows)
open MakerClock (ptr stamp)
open CollectRows (Book)
open CollectTable (input)
open CancelIsolatedIndex (count rest Original)
open CancelEntryReached (Reached)
open BankTable (descriptor)
open PlacementContext (base Pointers)
variable {s t u v w : SvmState} {p len height tail : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {keys : Nat → Key} {dir : RiskWire.Directory} {map : Nat → RiskWire.Keys}
    {i : Ptr} {m n : Nat} {corrected packed : Bool}

open CollectSequence (bind refused)
open CancelEntryAccount (Selected)
open CancelIsolatedIndex (cursor)
open CancelIsolatedBank (position load target)
open CancelWalkBank (Tail)
open CancelPriorSetup (staged setup)
open CancelClockLookup (depth)
open CollectView (View)
open CancelEntryIsolated (resume expired)
open CancelIsolatedPath (prior commit persist)
open CancelClockLookup (number)
open CancelClockService (now)
open CancelPriorBank (state)
variable {z post : SvmState} {ctx : Ptr}
open CancelPriorStart (before finish)
open CancelClockLookup (order addr)
open IndividualRead (terms Codec)
open PackedBytes (atOffset)
open RestingBalance (opened)

open CancelFinishInput (Context address row)
open CancelRightsBranch (needs)
open CancelClockService (slot)
open CancelFinishBranch (release assess available required)
open CancelCrossReleaseRule (debit)
open RestingBalance (held)
open CancelFundsRead (Allowed)
variable {x ma a q revision next : Ptr} {actor : Key} {margin ip old : Raw}

def total (ip : Raw) := word ip 137
def left (ip old : Raw) := total ip - debit old
def Ready (old ip : Raw) (revision : Ptr) :=
  Allowed old (terms old) revision (total ip) ∧ 0 < CancelMovementSlot.count ip

variable (input : CancelFinishInput.Input s x ma a q tail actor margin ip old)
include input

theorem releaseIff :
    CancelFunds.release tail revision (total ip) s = .ok next t ↔
      Allowed old (terms old) revision (total ip) ∧ next = left ip old ∧ t = s := by
  have room : terms old + 57 ≤ old.data.length := by rw [input.width];exact IndividualRead.room input.codec
  rw [input.offset,CancelFundsRead.released input.image room]
  have valid (ok : Allowed old (terms old) revision (total ip)) :
      (left ip old).toNat + held old (terms old) = (total ip).toNat := by
    have le := ok.2.2
    have limit := (total ip).toNat_lt
    have amount : (debit old).toNat = held old (terms old) := by
      rw [debit,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
    rw [left,u64_sub_toNat_noWrap (by omega),amount];omega
  constructor
  · rintro ⟨ok,num,same⟩
    have := valid ok
    exact ⟨ok,UInt64.toNat_inj.mp (by omega),same⟩
  · rintro ⟨ok,rfl,same⟩
    exact ⟨ok,valid ok,same⟩

omit input in
theorem sub (ok : Allowed old (terms old) revision (total ip)) :
    total ip - left ip old = debit old ∧ (debit old).toNat = held old (terms old) := by
  have le := ok.2.2
  have limit := (total ip).toNat_lt
  have amount : (debit old).toNat = held old (terms old) := by
    rw [debit,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
  have remains : (left ip old).toNat = (total ip).toNat - held old (terms old) := by
    rw [left,u64_sub_toNat_noWrap (by omega),amount]
  refine ⟨UInt64.toNat_inj.mp ?_,amount⟩
  rw [u64_sub_toNat_noWrap (by omega)];omega

theorem change (ok : Allowed old (terms old) revision (total ip)) :
    CancelSlot.change (a+53) (debit old) s = .ok () t ↔
      0 < CancelMovementSlot.count ip ∧ t = CancelSlotResult.written s (a+53) (debit old) := by
  have len := input.size
  have rest : s.readU64 (a+137) = total ip := OwnerRead.wordAt input.position 137 (by omega)
  have num : (s.readU32 (a+145)).toNat = CancelMovementSlot.count ip := read32 input.position 145 (by omega)
  have bound : CancelSlotResult.allowed s (a+53) (debit old) ↔ 0 < CancelMovementSlot.count ip := by
    unfold CancelSlotResult.allowed
    rw [UInt64.add_assoc,UInt64.add_assoc]
    change (debit old).toNat ≤ (s.readU64 (a+137)).toNat ∧ 0 < (s.readU32 (a+145)).toNat ↔ _
    rw [rest,num,(sub ok).2,and_iff_right ok.2.2]
  rw [CancelSlotResult.result,bound]

theorem address (high : 0x400000000 ≤ a.toNat) :
    inputAddr (a+53) 96 s = .ok (a+53) s := by
  have fit := input.position.fits
  rw [input.size] at fit
  have pos : (a+53).toNat = a.toNat+53 := u64_add_ofNat_toNat_noWrap (k:=53) (by omega)
  exact inputAddr_ok (by omega) (by change (a+53).toNat + 96 < 2^64;omega) s

end Program.CancelFinishAmount
