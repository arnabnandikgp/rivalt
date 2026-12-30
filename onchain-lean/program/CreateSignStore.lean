import CreateSingle

namespace Program.CreateSignStore
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage StoreImage

/-! The signing domain stores two ordered 32-byte fields and a
two-byte schema number. It refuses an all-zero genesis field. -/

theorem nonzero {s : SvmState} {ptr : Ptr} {k : Key} (data : AccountImage.KeyAt s ptr k) :
    Create.nonzero ptr s = .ok (decide (k ≠ 0)) s := by
  have h := CreateFresh.literal data ⟨0,0,0,0⟩ 0 (by decide)
  simp only [readPubkey,Pubkey.mk.injEq] at h
  simp only [Create.nonzero,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,UInt64.add_zero]
  change SvmStep.ok _ s = SvmStep.ok _ s
  congr 1
  apply Bool.eq_iff_iff.mpr
  simpa [and_assoc] using not_congr h

abbrev tag : Ptr := 0x639d0f8ee9227462
def record (dom genesis : Key) (b : UInt8) :=
  [98,116,34,233,142,15,157,99,7,b] ++ (asBytes dom ++ asBytes genesis ++ encode 2 7)

def save (d k msg : Ptr) (b : UInt8) : SolanaM Unit := do
  Create.init d tag b
  let a := AccountView.dataPtr d
  memcpy (a+10) k 32
  memcpy (a+42) msg 32
  storeU16 a 74 7

theorem written {s : SvmState} {d k msg : Ptr} {dom genesis : Key} {xs : Bytes}
    (im : BytesAt s (AccountView.dataPtr d) xs) (size : xs.length = 76)
    (domain : BytesAt s k (asBytes dom)) (chain : BytesAt s msg (asBytes genesis))
    (left : k.toNat + 32 ≤ (AccountView.dataPtr d).toNat)
    (right : (AccountView.dataPtr d).toNat + 76 ≤ msg.toNat) (b : UInt8) :
    ∃ post, save d k msg b s = .ok () post ∧ Updated s post (AccountView.dataPtr d) (record dom genesis b) := by
  obtain ⟨start,h⟩ := CreateStore.init im (by omega) tag b
  have le : (asBytes dom).length = 32 := width ..
  have re : (asBytes genesis).length = 32 := width ..
  have l0 : (encode 8 tag.toNat ++ [7,b] ++ xs.drop 10).length = 76 := by simp [size,width]
  obtain ⟨first,w1⟩ := CreateStore.copy h.data (CreateStore.preserved h domain (.inr (by rw [le];exact left)))
    10 32 le (by decide) (by rw [l0];decide) (.inr (by rw [le];exact left))
  rw [CreateStore.extend _ _ _ 10 (by simp [width]),le] at w1
  have l1 : (encode 8 tag.toNat ++ [7,b] ++ asBytes dom ++ xs.drop (10+32)).length = 76 := by
    simp [width,le,size]
  have one := StoreImage.compose h w1 (l0.trans l1.symm)
  obtain ⟨second,w2⟩ := CreateStore.copy one.data
    (CreateStore.preserved one chain (.inl (by rw [l1];exact right)))
    42 32 re (by decide) (by rw [l1];decide) (.inl (by rw [l1];exact right))
  rw [show 10+32 = 42 by rfl,CreateStore.extend _ _ _ 42 (by simp [width,le]),re] at w2
  have l2 : (encode 8 tag.toNat ++ [7,b] ++ asBytes dom ++ asBytes genesis ++ xs.drop (42+32)).length = 76 := by
    simp [width,le,re,size]
  have two := StoreImage.compose one w2 (l1.trans l2.symm)
  have w3 := OwnerDual.half two.data 74 7 (by rw [l2];decide)
  rw [show 42+32 = 74 by rfl,CreateStore.extend _ _ _ 74 (by simp [width,le,re]),
    width,List.drop_eq_nil_of_le (by omega : xs.length ≤ 74+2),List.append_nil] at w3
  have all := StoreImage.compose two w3 (by simp [width,le,re,size])
  simp only [List.append_assoc] at all
  refine ⟨_,?_,all⟩
  simp only [show UInt64.ofNat 10 = 10 by rfl,show UInt64.ofNat 42 = 42 by rfl] at first second
  simp only [save,Bind.bind,SolanaM.bind,start,first,second]
  rfl

end Program.CreateSignStore
