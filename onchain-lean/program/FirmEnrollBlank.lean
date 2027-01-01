import FirmEnrollRequest

namespace Program.FirmEnrollBlank
open Venue Wire
open LeanSVM LeanSVM.Verify CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
open BankWire (message)
open BankTable (descriptor)
open MakerWire (row)
open BankSetupSearch (base Scratch)
open CreateSingle (Opened Mapping Permitted)
open CreateBank (Allocated cost funds)
variable {s t u v w post args : SvmState} {p g o q a b c y pid ix len count : Ptr}
  {gov owner cfg reg cap book sys out : Raw} {e : FirmRule.Env} {xs : List SerializedAccSpec}
  {keys : Nat → Key} {bump : UInt8}
open FirmEnrollRoute
variable {env : Governance.Env}
open FirmWriteRule (blank)
open Governance (asBytes)
open CreateStore (extend copy preserved)

theorem initialized (empty : BytesAt t (data c) (Creation.zeros 1750))
    (who : Address.Stored t (name o) owner.account.key)
    (ref : Address.Stored t (name b) cap.account.key)
    (beforeOwner : (name o).toNat+32 ≤ (data c).toNat)
    (beforeLane : (name b).toNat+32 ≤ (data c).toNat)
    (e : FirmRule.Env) (book : Raw) (k : UInt8) :
    ∃ u, init o b c k t = .ok () u ∧
      FundChunk.Chunk t u (data c) 1750 (blank e owner cap book k).data := by
  let z := Creation.zeros 1750
  have n : z.length = 1750 := List.length_replicate
  obtain ⟨step,h⟩ := CreateStore.init (d := c) empty (by change 10 ≤ z.length;omega)
    0x682b5532f0d36bfc k
  change StoreImage.Updated t _ (data c) ((FirmRule.tag ++ [7,k]) ++ z.drop 10) at h
  have size : (FirmRule.tag ++ [7,k] ++ z.drop 10).length = 1750 := by
    rw [List.length_append,List.length_drop,n];rfl
  have laneAt := preserved h ref.bytes (.inr (by rw [width];exact beforeLane))
  obtain ⟨one,left⟩ := copy h.data laneAt 10 32 (by rw [width];rfl)
    (by decide) (by rw [size];decide) (.inr (by rw [width];exact beforeLane))
  have both := StoreImage.compose h left (overwrite _ _ 10 (by rw [width,size];decide)).1.symm
  rw [extend _ _ _ 10 (by rfl),width] at both
  have len : (FirmRule.tag ++ [7,k] ++ encode 32 cap.account.key.toNat ++ z.drop 42).length = 1750 := by
    simp only [List.length_append,List.length_drop,n,width];rfl
  have ownerAt := preserved both who.bytes (.inr (by rw [width];exact beforeOwner))
  obtain ⟨two,right⟩ := copy both.data ownerAt 42 32 (by rw [width];rfl)
    (by decide) (by rw [len];decide) (.inr (by rw [width];exact beforeOwner))
  have finish := StoreImage.compose both right (overwrite _ _ 42 (by rw [width,len];decide)).1.symm
  rw [extend _ _ _ 42 (by rw [List.length_append,width];rfl),width] at finish
  rw [show 42+32 = 74 by rfl,show z = List.replicate 1750 0 by rfl,List.drop_replicate] at finish
  refine ⟨_,?_,FirmTransitions.newSize e owner cap book k,finish,rfl⟩
  change memcpy (data c+10) (name b) 32 _ = _ at one
  rw [init,MakerClock.bind step,MakerClock.bind one]
  exact two

theorem emptySize (e : FirmRule.Env) (owner cap book : Raw) (k : UInt8) :
    FirmDecode.size ((blank e owner cap book k).data.drop 187) = 27 := by
  let head := FirmRule.tag ++ [7,k] ++ asBytes cap.account.key ++ asBytes owner.account.key
  have len : head.length = 74 := by simp only [head,asBytes,List.length_append,width];rfl
  have tail : (blank e owner cap book k).data.drop 187 = List.replicate 1563 0 := by
    change (head ++ List.replicate 1676 0).drop 187 = _
    rw [show 187 = head.length+113 by omega,← List.drop_drop,List.drop_left,List.drop_replicate]
  rw [tail]
  simp only [FirmDecode.size,FirmDecode.asks,FirmDecode.bids,Wire.read,List.drop_replicate,
    List.take_replicate,OwnerBook.zeros]
  <;> rfl

end Program.FirmEnrollBlank
