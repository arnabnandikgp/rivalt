import CancelAliasLocate
import PlacementIndividualAliasSnapshot

namespace Program.CancelAliasSnapshot
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind)
open CancelAliasMask (Original)
open CancelIsolatedIndex (count)
variable {s t u v w z : SvmState} {ctx p len q acc slot buf pid n a : Ptr}
    {xs : List SerializedAccSpec} {m d i : Nat}

open PlacementIndividualAliasSearch (derive start)
open CollectView (Effect)
open CollectLookup (mark)
open CancelAliasWindow (Window effect advance lookup)
open CollectSelected (Found)
variable {f : Found} {domain : Ptr}

open AccountView (dataPtr)

open PlacementIndividualAliasSnapshot (inspected)

theorem snapshot (h : Window s t p xs len ctx m) (room : 192 ≤ t.stackSp.toNat)
    (op : Collect.snapshot ctx slot t = .ok a u) :
    Effect t u ctx 192 ∧ Original xs (u.readU64 (ctx+32)) := by
  obtain ⟨resolved,rate⟩ := (CollectConnect.snapshot ..).mp op
  rw [CollectSelected.split,bind_ok_iff] at resolved
  obtain ⟨f,v,found,pass⟩ := resolved
  obtain ⟨rfl,rfl⟩ := inspected pass
  obtain ⟨fr,bits,lo,hi⟩ := CancelAliasLocate.locate h room found
  exact ⟨fr,bits⟩

end Program.CancelAliasSnapshot
