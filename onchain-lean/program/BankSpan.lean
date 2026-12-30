import BankSlot

namespace Program.BankSpan
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire OwnerAdmission OwnerEntry
variable {s t : SvmState} {p len : Ptr} {a b d : SerializedAccSpec}
    {r : Runtime} {xs : List SerializedAccSpec} {i : Nat}

/-! A slot header and its data occupy ordered intervals. Derive
disjointness from the serializer's stride, including variable padding. -/
structure Bounds (q next : Ptr) (n : Nat) : Prop where
  base : ACC_MEM_LO.toNat ≤ q.toNat
  key : (AccountView.keyPtr q).toNat = q.toNat+8
  data : (AccountView.dataPtr q).toNat = q.toNat+88
  limit : (AccountView.dataPtr q).toNat+n ≤ next.toNat

theorem bounds (wire : ValidSerializedInput s p xs len)
    (atIndex : xs[i]? = some a) (original : a.isDup = false) :
    Bounds (accPtr p xs i) (accPtr p xs (i+1)) a.dataLen.toNat := by
  obtain ⟨_,low,room,_,fit⟩ := BankLayout.slot wire atIndex original
  have data : (AccountView.dataPtr (accPtr p xs i)).toNat = (accPtr p xs i).toNat+88 :=
    u64_add_ofNat_toNat_noWrap (k := 88) (by omega)
  exact ⟨low,u64_add_ofNat_toNat_noWrap (k := 8) (by omega),data,by rw [data];omega⟩

theorem before {q next : Ptr} {n : Nat} (span : Bounds q next n) :
    (AccountView.keyPtr q).toNat+32 ≤ (AccountView.dataPtr q).toNat ∧
    (AccountView.dataPtr q).toNat+n ≤ next.toNat := by
  rw [span.key,span.data]
  have h := span.limit
  rw [span.data] at h
  omega

theorem disjoint {q next last : Ptr} {n k : Nat}
    (x : Bounds q next n) (y : Bounds next last k) :
    (AccountView.dataPtr q).toNat+n ≤ (AccountView.keyPtr next).toNat ∧
    (AccountView.dataPtr q).toNat+n ≤ (AccountView.dataPtr next).toNat := by
  rw [y.key,y.data]
  have h := x.limit
  omega

end Program.BankSpan
