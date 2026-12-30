import RegisterPositionGuard

namespace Program.RegisterPositionWrite
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage StoreImage CreateMarginStore CreateGrantStore RegisterExec

/-! The program writes the domain and market before asking for the
shard. The intervening cross flag is the original zero from creation. -/

def pre (x : Key) (dom mid : Bytes) (b : UInt8) := prefixBytes x b ++ dom ++ [0] ++ mid
def pending (x : Key) (dom mid : Bytes) (b : UInt8) := pre x dom mid b ++ (base x b).drop 79

def fields (d l : Ptr) : SolanaM Unit := do
  RegisterWrite.copied d (l+10)
  storeU32 (AccountView.dataPtr d) 75 (← loadU32 l 42)

variable {s : SvmState} {d l : Ptr} {x : Key} {b : UInt8} {dom mid : Bytes}

theorem written (im : BytesAt s (AccountView.dataPtr d) (base x b))
    (input : BytesAt s (l+10) dom) (len : dom.length = 32)
    (market : BytesAt s (l+42) mid) (size : mid.length = 4)
    (left : Apart (AccountView.dataPtr d) (l+10) 124 32)
    (right : Apart (AccountView.dataPtr d) (l+42) 124 4) :
    ∃ t, fields d l s = .ok () t ∧ Updated s t (AccountView.dataPtr d) (pending x dom mid b) ∧
      t.stackSp = s.stackSp := by
  obtain ⟨t,op,h,sp⟩ := RegisterWrite.domain im input len left
  have lx : (prefixBytes x b).length = 42 := by simp [prefixBytes,asBytes,width]
  have n : (base x b).length = 124 := by simp [base,lx,Creation.zeros,width]
  have space : ((prefixBytes x b ++ dom) ++ [0]).length = 75 := by simp [lx,len]
  have skip : Filled s t (AccountView.dataPtr d) (base x b) ((prefixBytes x b ++ dom) ++ [0]) := by
    have tail : (base x b).drop 74 = [0] ++ (base x b).drop 75 := by
      rw [base,List.append_assoc,List.append_assoc,show 74 = 42+32 by rfl,show 75 = 42+33 by rfl,
        ← List.drop_drop,← List.drop_drop,List.drop_left' lx]
      rfl
    refine ⟨by rw [space,n];decide,?_⟩
    have first := h.2
    rw [List.length_append,lx,len,tail] at first
    rw [space,List.append_assoc]
    exact first
  have src := CreateStore.preserved skip.2 market (by rw [full skip,n,size];exact right)
  have value := copyId skip.2.data src size 75 (by rw [full skip,n];decide)
  have all := (push skip space (by rw [size,n];decide) value).2
  rw [List.length_append,space,size] at all
  refine ⟨_,?_,all,sp⟩
  simp only [fields,Bind.bind,SolanaM.bind,op,loadU32,rawLoadU32]
  rfl

theorem finish (im : BytesAt s (AccountView.dataPtr d) (pending x dom mid b))
    (len : dom.length = 32) (size : mid.length = 4) (shard : UInt16) :
    Updated s (s.writeU16 (AccountView.dataPtr d+79) shard) (AccountView.dataPtr d)
      (RegisterExec.record x dom 0 mid shard b) := by
  have lx : (prefixBytes x b).length = 42 := by simp [prefixBytes,asBytes,width]
  have n : (base x b).length = 124 := by simp [base,lx,Creation.zeros,width]
  have idx : (pre x dom mid b).length = 79 := by simp [pre,lx,len,size]
  have set := OwnerDual.half im 79 shard (by simp [pending,idx,n])
  have tail : (base x b).drop 81 = Creation.zeros 27 ++ encode 8 1 ++ Creation.zeros 8 := by
    rw [base,List.append_assoc,List.append_assoc,show 81 = 42+39 by rfl,← List.drop_drop,List.drop_left' lx]
    rfl
  unfold pending at set
  rw [CreateStore.extend _ _ _ _ idx,width,tail] at set
  simp only [pre,List.append_assoc] at set
  simp only [RegisterExec.record,List.append_assoc]
  exact set

end Program.RegisterPositionWrite
