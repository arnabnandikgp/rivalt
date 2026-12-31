import PlacementSeekSelect

namespace Program.PlacementSeekComplete
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open BankTable (descriptor record)
open AccountImage (KeyAt)
variable {s t u : SvmState} {p len q n left : Ptr} {xs : List SerializedAccSpec}
    {k : Key} {i j used num : Nat}
variable {idx bits old pid id : Ptr}
open PlacementBankTail (count)
open PlacementSeekMask
open CollectLookup (mark)
variable {ctx out bound : Ptr}
open PlacementBankStep (Ready)
variable {e : Governance.Env} {height : Ptr} {b : Bool}

theorem complete (wire : ValidSerializedInput s p xs len)
    (ready : Ready s p xs len height e b) (orig : Original xs bits)
    (ok : PlacementExtras.complete (count xs) bits = true) : BankOriginal.Unique xs := by
  intro j hi
  by_cases early : j < 10
  · exact PlacementRawShape.original ready.1.2 j early
  · exact PlacementSeekMask.complete wire ready.1.1 ready.2.1.2.2.2.1 orig ok j (by omega) hi

theorem finish (wire : ValidSerializedInput s p xs len)
    (ready : Ready s p xs len height e b)
    (size : t.readU64 (ctx+24) = count xs) (orig : Original xs (t.readU64 (ctx+32)))
    (ok : Collect.finish ctx t = .ok () u) : BankOriginal.Unique xs := by
  have many := ready.1.1
  have cap := ready.2.1.2.2.2.1
  have eq := MakerRoute.countEq wire
  have bound : (t.readU64 (ctx+24)).toNat ≤ 64 := by
    rw [size,count,UInt64.toNat_sub_of_le _ _ (by rw [UInt64.le_iff_toNat_le,eq];exact many),
      eq,show (10:Ptr).toNat = 10 by rfl]
    omega
  have seen := ((CollectMask.checked t ctx bound u).mp ok).1
  apply complete wire ready orig
  change (t.readU64 (ctx+32) == CollectMask.mask (count xs)) = true
  rw [beq_iff_eq,← size,CollectMask.allBits _ _ bound]
  exact seen

theorem canonical {keys : Nat → Key} (wire : ValidSerializedInput s p xs len)
    (ready : Ready s p xs len height e b) (canon : BankAlias.Canonical xs keys)
    (orig : Original xs bits) (ok : PlacementExtras.complete (count xs) bits = true) :
    BankAlias.Distinct keys xs.length :=
  (BankAlias.distinct canon).mp (complete wire ready orig ok)

end Program.PlacementSeekComplete
