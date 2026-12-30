import RegisterExec

namespace Program.RegisterWrite
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage StoreImage CreateMarginStore CreateGrantStore RegisterExec

/-! Source slices come from the checked account image. The domain
copy overwrites only bytes 42 through 73 of the new membership. -/

theorem slice {s : SvmState} {p : Ptr} {a : Raw} (h : BytesAt s p a.data)
    (i n : Nat) (room : i+n ≤ a.data.length) (pos : 0 < n) :
    BytesAt s (p+UInt64.ofNat i) (field a i n) ∧ (field a i n).length = n := by
  have size : (field a i n).length = n := by simp [field];omega
  have fit := h.fits
  refine ⟨⟨?_,?_⟩,size⟩
  · rw [u64_add_ofNat_toNat_noWrap (by omega),size]
    omega
  · intro j hj
    rw [UInt64.add_assoc,← UInt64.ofNat_add,h.data _ (by omega)]
    simp only [field,List.getElem_take,List.getElem_drop]

def copied (d src : Ptr) := memcpy (AccountView.dataPtr d+42) src 32

theorem domain {s : SvmState} {d src : Ptr} {x : Key} {b : UInt8} {dom : Bytes}
    (im : BytesAt s (AccountView.dataPtr d) (base x b)) (input : BytesAt s src dom)
    (len : dom.length = 32) (sep : Apart (AccountView.dataPtr d) src 124 32) :
    ∃ t, copied d src s = .ok () t ∧ Filled s t (AccountView.dataPtr d) (base x b)
      (prefixBytes x b ++ dom) ∧ t.stackSp = s.stackSp := by
  have lx : (prefixBytes x b).length = 42 := by simp [prefixBytes,asBytes,width]
  have size : (base x b).length = 124 := by simp [base,lx,Creation.zeros,width]
  have init : Filled s s (AccountView.dataPtr d) (base x b) (prefixBytes x b) := by
    refine ⟨by rw [lx,size];decide,?_⟩
    rw [base,List.append_assoc,List.append_assoc,List.drop_left]
    exact ⟨im,fun _ _ => rfl,rfl⟩
  have used := CreateMarginStore.append init input 42 32 lx len (by decide)
    (by rw [size];decide) (by rw [size,len];exact sep)
  exact ⟨_,used.1,used.2,rfl⟩

def cross (d src : Ptr) : SolanaM Unit := do
  copied d src
  storeU8 (AccountView.dataPtr d) 74 1

theorem crossWrite {s : SvmState} {d src : Ptr} {x : Key} {b : UInt8} {dom : Bytes}
    (im : BytesAt s (AccountView.dataPtr d) (base x b)) (input : BytesAt s src dom)
    (len : dom.length = 32) (sep : Apart (AccountView.dataPtr d) src 124 32) :
    ∃ post, cross d src s = .ok () post ∧ Updated s post (AccountView.dataPtr d)
      (RegisterExec.record x dom 1 (Creation.zeros 4) 0 b) := by
  obtain ⟨t,op,h,_⟩ := domain im input len sep
  have lx : (prefixBytes x b).length = 42 := by simp [prefixBytes,asBytes,width]
  have size : (base x b).length = 124 := by simp [base,lx,Creation.zeros,width]
  have flag := StoreImage.byte h.2.data 74 1 (by rw [full h,size];decide)
  have all := (push h (by simp [lx,len]) (by rw [size];decide) flag).2
  have tail : (base x b).drop 75 =
      Creation.zeros 4 ++ encode 2 0 ++ Creation.zeros 27 ++ encode 8 1 ++ Creation.zeros 8 := by
    rw [base,List.append_assoc,List.append_assoc,show 75 = 42+33 by rfl,← List.drop_drop,List.drop_left' lx]
    rfl
  rw [List.length_append,List.length_append,lx,len,
    show 42+32+[(1:UInt8)].length = 75 by rfl,tail] at all
  simp only [List.append_assoc] at all
  refine ⟨t.writeU8 (AccountView.dataPtr d+74) 1,?_,?_⟩
  · simp only [cross,Bind.bind,SolanaM.bind,op];rfl
  · simp only [RegisterExec.record,List.append_assoc]
    exact all

end Program.RegisterWrite
