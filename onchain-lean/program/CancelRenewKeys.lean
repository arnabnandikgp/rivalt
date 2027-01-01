import CancelSoloSigned
import BankRetain

namespace Program.CancelRenewKeys
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput (Frame compose after)
open AccountView (keyPtr dataPtr)
open CollectView (View Effect)
open CollectTable (input)
open CancelIsolatedIndex (cursor count rest)
open CancelIsolatedBank (position)
open CancelWalkBank (Tail)
open BankTable (descriptor record)
open BankWithdrawalTable (segment)
variable {s t u v w z post : SvmState} {p len ctx a i held : Ptr} {xs : List SerializedAccSpec}
    {keys : Nat → Key} {n m j : Nat} {used : List Key} {bits : Ptr} {ip : Raw}

/-- Account identity comes from the serializer. A changed reservation
cannot add a new key or move the bit that denotes its original slot. -/
theorem names (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :
    (rest s p xs).map (·.account.key) = (rest t p xs).map (·.account.key) := by
  rw [rest,rest,segment,segment,List.map_map,List.map_map]
  rfl

theorem tracked (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec)
    (old : CollectMask.Tracked bits (rest s p xs) used) :
    CollectMask.Tracked bits (rest t p xs) used := by
  intro j
  rw [old]
  have transfer (s t : SvmState)
      (hit : ∃ x, (rest s p xs)[j]? = some x ∧ x.account.key ∈ used) :
      ∃ x, (rest t p xs)[j]? = some x ∧ x.account.key ∈ used := by
    obtain ⟨x,idx,mem⟩ := hit
    have eq := congrArg (fun l : List Key => l[j]?) (names s t p xs)
    simp only [List.getElem?_map,idx,Option.map_some] at eq
    cases found : (rest t p xs)[j]? with
    | none => rw [found] at eq;contradiction
    | some y =>
      rw [found] at eq
      have key : x.account.key = y.account.key := Option.some.inj eq
      exact ⟨_,rfl,by rw [← key];exact mem⟩
  exact ⟨transfer s t,transfer t s⟩

theorem known (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec)
    (old : ∀ k ∈ used, ∃ x ∈ rest s p xs, x.account.key = k) :
    ∀ k ∈ used, ∃ x ∈ rest t p xs, x.account.key = k := by
  intro k mem
  have hit : k ∈ (rest s p xs).map (·.account.key) := List.mem_map.mpr (old k mem)
  rw [names s t] at hit
  exact List.mem_map.mp hit

theorem table (h : BankObserved.Input t p xs len) (suffix : Tail xs keys)
    (lo : 7 ≤ j) (hi : j+m ≤ xs.length) :
    CollectTable.Table t (accPtr p xs j) (segment t p xs j m) := by
  induction m generalizing j with
  | zero => trivial
  | succ m ih =>
    have idx : j < xs.length := by omega
    have orig := suffix.original j lo idx
    rw [segment,List.range'_succ,List.map_cons,CollectTable.Table,
      BankWithdrawalSlot.following h idx orig (BankObserved.initial _)]
    exact ⟨BankWithdrawalSlot.image h idx orig (suffix.passive j lo idx),
      BankWithdrawalSlot.limit h idx orig,ih (by omega) (by omega)⟩

end Program.CancelRenewKeys
