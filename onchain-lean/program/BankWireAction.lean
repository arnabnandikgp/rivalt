import BankWirePrepared

namespace Program.BankWireAction
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankPair BankWire BankCalls
variable {xs : List SerializedAccSpec} {r : Runtime} {keys : Nat → Key}
    {a d : SerializedAccSpec} {q width : Ptr} {o m : Raw} {data : Bytes}
    (wire : ValidSerializedInput s p [a,d] len)
    (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat)
open BankWirePair OwnerAdmission
variable (h : Context s p a d len r) (link : Invocation s p a d len r)
    (init : OwnerPair.Initialized r (first s p a d) (second s p a d))
open BankWirePrepared OwnerRetire

include link init

theorem retirement (tag : (message s p [a,d] len).take 8 = closeTag) :
    Matches s p [a,d] r (clock s) (first s p a d) (second s p a d) closeTag
      (call p a d len 8 s) := by
  obtain ⟨t,ready,step⟩ := prepared link init 8
  rw [show (8 : Ptr).toNat = 8 by rfl,tag] at ready
  rw [step,ite_eq_left (show ((8:Ptr) != 0) = true by decide)]
  exact preparedResult ready (inputs link).1.size init (clock s)

theorem delegation (room : 49 ≤ len)
    (tag : (message s p [a,d] len).take 8 = OwnerGrant.tag) :
    Matches s p [a,d] r (clock s) (first s p a d) (second s p a d)
      ((message s p [a,d] len).take 49) (call p a d len 49 s) := by
  obtain ⟨t,ready,step⟩ := prepared link init 49
  rw [show (49 : Ptr).toNat = 49 by rfl] at ready
  obtain ⟨view,apart⟩ := inputs link
  rw [step,ite_eq_left (show ((49:Ptr) != 0) = true by decide)]
  apply OwnerGrant.preparedResult ready _ view.size view.aboveM view.aboveIx _ apart link.aligned rfl
  · rw [List.length_take,message,BankWire.length]
    exact Nat.min_eq_left (UInt64.le_iff_toNat_le.mp room)
  · rw [List.take_take,show min 8 49 = 8 by decide,tag]

end Program.BankWireAction
