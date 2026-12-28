import BankLinked
import BankPreserve

namespace Program.BankRegions
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire OwnerAdmission OwnerEntry
variable {s t : SvmState} {p len : Ptr} {a b d : SerializedAccSpec}
    {r : Runtime} {xs : List SerializedAccSpec} {i : Nat}

open BankTriple BankFrame
variable {x y : Raw} {events : List Bytes}

structure Unchanged (s t : SvmState) (p : Ptr) (a b d : SerializedAccSpec) : Prop where
  front : ∀ q : Ptr, ∀ n, p.toNat ≤ q.toNat →
    q.toNat+n ≤ (parent p [a,b,d]).toNat → same s t q n
  middle : same s t (OwnerThree.other p [a,b,d]) 88
  tail : ∀ q : Ptr, ∀ n, (afterAccsPtr p [a,b,d]).toNat ≤ q.toNat → same s t q n

theorem regions (h : Input s p a b d len r)
    (eff : OwnerTriple.Effects s t (parent p [a,b,d]) (OwnerThree.second p [a,b,d]) x y events)
    (left : x.data.length = 1698) (right : y.data.length = d.dataLen.toNat) :
    Unchanged s t p a b d := by
  have frame := eff.frame
  rw [left,right] at frame
  have low := h.wire.aboveAccLo
  have below := h.below
  have first := (firstBound h).limit
  have last := lastBound h
  have start := last.base
  have offset := last.data
  have stop := last.limit
  change (parent p [a,b,d]).toNat+1698 ≤ _ at first
  change (OwnerThree.second p [a,b,d]).toNat = _ at offset
  change (OwnerThree.second p [a,b,d]).toNat+_ ≤ _ at stop
  constructor
  · intro q n ge le j lower upper
    apply frame j (by omega) <;> unfold inSpanNat <;> omega
  · intro j lower upper
    apply frame j (by omega) <;> unfold inSpanNat <;> omega
  · intro q n ge j lower upper
    apply frame j (by omega) <;> unfold inSpanNat <;> omega

theorem headerEnd (h : Input s p a b d len r) :
    (acc p [a,b,d]).toNat+88 = (parent p [a,b,d]).toNat ∧
    (OwnerThree.other p [a,b,d]).toNat+88 = (OwnerThree.second p [a,b,d]).toNat :=
  ⟨(firstBound h).data.symm,(lastBound h).data.symm⟩

end Program.BankRegions
