import CreateSingle

namespace Program.CreateMarginStore
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage StoreImage

/-! Copy into the next unfilled part of the record. Each step
preserves the tail of the zeroed allocation and all outside memory. -/

def Apart (p q : Ptr) (n m : Nat) : Prop :=
  p.toNat + n ≤ q.toNat ∨ q.toNat + m ≤ p.toNat

def Filled (s t : SvmState) (p : Ptr) (xs pre : Bytes) : Prop :=
  pre.length ≤ xs.length ∧ Updated s t p (pre ++ xs.drop pre.length)

theorem start {s : SvmState} {d : Ptr} {xs : Bytes} (im : BytesAt s (AccountView.dataPtr d) xs)
    (room : 10 ≤ xs.length) (tag : Ptr) (b : UInt8) :
    Filled s (CreateStore.header s (AccountView.dataPtr d) tag b) (AccountView.dataPtr d)
      xs (encode 8 tag.toNat ++ [7,b]) := by
  have len : (encode 8 tag.toNat ++ [7,b]).length = 10 := by simp [width]
  unfold Filled
  rw [len]
  exact ⟨room,(CreateStore.init im room tag b).2⟩

theorem append {s t : SvmState} {p src : Ptr} {xs pre ys : Bytes}
    (h : Filled s t p xs pre) (input : BytesAt s src ys) (i n : Ptr)
    (index : pre.length = i.toNat) (len : ys.length = n.toNat) (pos : 0 < n.toNat)
    (room : i.toNat + n.toNat ≤ xs.length) (sep : Apart p src xs.length ys.length) :
    memcpy (p+i) src n t = .ok () (OwnerBytes.afterCopy t (p+i) src n) ∧
    Filled s (OwnerBytes.afterCopy t (p+i) src n) p xs (pre ++ ys) := by
  have total : (pre ++ xs.drop pre.length).length = xs.length := by
    rw [List.length_append,List.length_drop];omega
  have disjoint : Apart p src (pre ++ xs.drop pre.length).length ys.length := by rw [total];exact sep
  obtain ⟨step,updated⟩ := CreateStore.copy h.2.data (CreateStore.preserved h.2 input disjoint)
    pre.length n len pos (by rw [total,index];exact room) disjoint
  have off : UInt64.ofNat pre.length = i := by rw [index,UInt64.ofNat_toNat]
  rw [off] at step updated
  rw [CreateStore.extend _ _ _ _ rfl,← List.length_append] at updated
  have fits : (pre ++ ys).length ≤ xs.length := by rw [List.length_append,index,len];exact room
  refine ⟨step,fits,StoreImage.compose h.2 updated ?_⟩
  rw [total,List.length_append,List.length_drop,Nat.add_sub_of_le fits]

abbrev tag : Ptr := 0x30a1c450c38e1198
def fields (id : UInt32) (mode : UInt8) := encode 4 id.toNat ++ [mode]
def bytes (dom owner : Key) (id : UInt32) (mode b : UInt8) :=
  [152,17,142,195,80,196,161,48,7,b] ++ asBytes dom ++ asBytes owner ++ encode 4 id.toNat ++
    [mode] ++ Creation.zeros 22 ++ encode 8 1 ++ Creation.zeros 1589

def save (d dom owner msg : Ptr) (b : UInt8) : SolanaM Unit := do
  Create.init d tag b
  let p := AccountView.dataPtr d
  memcpy (p+10) dom 32
  memcpy (p+42) owner 32
  memcpy (p+74) msg 5
  storeU64 p 101 1

theorem tail (pre : Bytes) (size : pre.length = 79) :
    write64 (pre ++ (Creation.zeros 1698).drop pre.length) 101 1 =
      pre ++ Creation.zeros 22 ++ encode 8 1 ++ Creation.zeros 1589 := by
  have split : (Creation.zeros 1698).drop 79 = Creation.zeros 22 ++ (Creation.zeros 1698).drop 101 := by
    have h := List.take_append_drop 22 ((Creation.zeros 1698).drop 79)
    rw [List.drop_drop,show 79+22 = 101 by rfl] at h
    have eq : (((Creation.zeros 1698).drop 79).take 22) = Creation.zeros 22 := by
      unfold Creation.zeros
      rw [List.drop_replicate,List.take_replicate]
      rfl
    rw [eq] at h
    exact h.symm
  rw [size,split,← List.append_assoc,write64,CreateStore.extend _ _ _ 101
    (by simp [size,Creation.zeros]),width]
  have eq : (Creation.zeros 1698).drop (101+8) = Creation.zeros 1589 := by
    unfold Creation.zeros
    rw [List.drop_replicate]
  rw [eq]
  rfl

theorem written {s : SvmState} {d dom owner msg : Ptr} {x y : Key} {id : UInt32} {mode : UInt8}
    (im : BytesAt s (AccountView.dataPtr d) (Creation.zeros 1698))
    (domain : BytesAt s dom (asBytes x)) (payer : BytesAt s owner (asBytes y))
    (terms : BytesAt s msg (fields id mode))
    (dx : Apart (AccountView.dataPtr d) dom 1698 32)
    (dy : Apart (AccountView.dataPtr d) owner 1698 32)
    (ix : Apart (AccountView.dataPtr d) msg 1698 5) (b : UInt8) :
    ∃ post, save d dom owner msg b s = .ok () post ∧
      Updated s post (AccountView.dataPtr d) (bytes x y id mode b) := by
  have full : (Creation.zeros 1698).length = 1698 := List.length_replicate
  have lenX : (asBytes x).length = 32 := width ..
  have lenY : (asBytes y).length = 32 := width ..
  have lenM : (fields id mode).length = 5 := by simp [fields,width]
  have room : 10 ≤ (Creation.zeros 1698).length := by rw [full];decide
  have first := start im room tag b
  have step := (CreateStore.init im room tag b).1
  have hdr : (encode 8 tag.toNat ++ [7,b]).length = 10 := by simp [width]
  obtain ⟨callX,hx⟩ := append first domain 10 32 hdr lenX (by decide)
    (by rw [full];decide) (by rw [full,lenX];exact dx)
  obtain ⟨callY,hy⟩ := append hx payer 42 32
    (by rw [List.length_append,hdr,lenX];rfl) lenY (by decide)
    (by rw [full];decide) (by rw [full,lenY];exact dy)
  obtain ⟨callM,hm⟩ := append hy terms 74 5
    (by rw [List.length_append,List.length_append,hdr,lenX,lenY];rfl) lenM (by decide)
    (by rw [full];decide) (by rw [full,lenM];exact ix)
  let pre := encode 8 tag.toNat ++ [7,b] ++ asBytes x ++ asBytes y ++ fields id mode
  have size : pre.length = 79 := by
    unfold pre
    rw [List.length_append,List.length_append,List.length_append,hdr,lenX,lenY,lenM]
  have len : (pre ++ (Creation.zeros 1698).drop pre.length).length = 1698 := by
    rw [List.length_append,List.length_drop,full,size]
  have one := StoreImage.word hm.2.data 101 1 (by rw [len];decide)
  have all := StoreImage.compose hm.2 one (length64 _ 101 1 (by rw [len];decide)).symm
  rw [tail pre size] at all
  have eq : pre ++ Creation.zeros 22 ++ encode 8 1 ++ Creation.zeros 1589 =
      bytes x y id mode b := by
    simp only [pre,fields,bytes,List.append_assoc]
    rfl
  rw [eq] at all
  refine ⟨_,?_,all⟩
  simp only [save,Bind.bind,SolanaM.bind,step,callX,callY,callM]
  rfl

end Program.CreateMarginStore
