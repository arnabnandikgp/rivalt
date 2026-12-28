import RegisterPage

namespace Program.RegisterPageWrite
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage RegisterTree RegisterPage StoreImage CreateMarginStore RegisterChildWrite

open CreateGrantStore (push full)

theorem written {s : SvmState} {p d : Ptr} {a : Raw} (id : UInt64) (b : UInt8)
    (im : BytesAt s (AccountView.dataPtr d) (Creation.zeros 4393))
    (src : BytesAt s (p+10) (field a 10 7)) (len : (field a 10 7).length = 7)
    (left : (p+10).toNat+7 ≤ (AccountView.dataPtr d).toNat) :
    ∃ post, RegisterPage.save p d b id s = .ok () post ∧
      Updated s post (AccountView.dataPtr d) (RegisterPage.record a id b) ∧
      post.stackSp = s.stackSp := by
  have n : (Creation.zeros 4393).length = 4393 := List.length_replicate
  have room : 10 ≤ (Creation.zeros 4393).length := by rw [n];decide
  have init := start im room pageTag b
  have step := (CreateStore.init im room pageTag b).1
  obtain ⟨op,h⟩ := CreateMarginStore.append init src 10 7 (by simp [width]) len
    (by decide) (by rw [n];decide) (.inr (by rw [len];exact left))
  have index := StoreImage.word h.2.data 17 id (by rw [full h,n];decide)
  have k := push h (by simp [width,len]) (by rw [width,n];decide) index
  have rev := StoreImage.word k.2.data 25 1 (by rw [full k,n];decide)
  have line := push k (by simp [width,len]) (by rw [width,n];decide) rev
  have all := line.2
  have suffix : (Creation.zeros 4393).drop 33 = Creation.zeros 4360 := by
    rw [Creation.zeros,List.drop_replicate];rfl
  rw [show (encode 8 pageTag.toNat ++ [7,b] ++ field a 10 7 ++ encode 8 id.toNat ++
    encode 8 (1:Ptr).toNat).length = 33 by simp [width,len],suffix] at all
  simp only [List.append_assoc] at all
  have eq : encode 8 pageTag.toNat ++ ([7,b] ++ (field a 10 7 ++ (encode 8 id.toNat ++
      (encode 8 (1:Ptr).toNat ++ Creation.zeros 4360)))) = RegisterPage.record a id b := by
    simp only [RegisterPage.record,RegisterPage.header,List.append_assoc];rfl
  rw [eq] at all
  refine ⟨_,?_,all,rfl⟩
  simp only [RegisterPage.save,Bind.bind,SolanaM.bind,step,op]
  rfl

end Program.RegisterPageWrite
