import ReleaseInactive

namespace Program.ReleasePayStore
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerDual

/-! Store the two cash balances after the record event. Incrementing
the parent revision may still fail after both stores. -/
def position (p : Raw) (left : Ptr) := {p with data := write64 p.data 45 left}
def parent (m : Raw) (right seq : Ptr) := {m with data := write64 (write64 m.data 83 right) 101 seq}

def pay (mp pp left right : Ptr) : SolanaM Unit := do
  storeU64 pp 45 left
  storeU64 mp 83 right
  Owner.bump mp 101

structure Input (s : SvmState) (mp pp : Ptr) (m p : Raw) : Prop where
  margin : BytesAt s mp m.data
  pos : BytesAt s pp p.data
  ms : m.data.length = 1698
  ps : p.data.length = 157
  sep : mp.toNat+1698 ≤ pp.toNat

variable {s : SvmState} {mp pp left right seq : Ptr} {m p o : Raw}

theorem stores (h : Input s mp pp m p) (left right : Ptr) :
    ∃ t, t.stackSp = s.stackSp ∧
      Both s t mp pp (write64 m.data 83 right) (position p left).data ∧
      pay mp pp left right s = Owner.bump mp 101 t ∧
      t.readU64 (mp+101) = word m 101 := by
  have sz := h.ms
  have len := h.ps
  have sep := h.sep
  have pre := start h.margin h.pos (by omega)
  have one := rightStep pre (StoreImage.word h.pos 45 left (by omega)) (length64 _ _ _ (by omega))
  have two := leftStep one (StoreImage.word one.left 83 right (by omega)) (length64 _ _ _ (by omega))
  exact ⟨(s.writeU64 (pp+45) left).writeU64 (mp+83) right,rfl,two,rfl,CashBump.unchanged (a := m) (j := 101) two.left (by omega) (by omega) (by decide)⟩

theorem exhausted (h : Input s mp pp m p) (left right : Ptr)
    (no : Transfer.next (word m 101) = none) :
    ∃ t, pay mp pp left right s = .err 6010 t ∧
      Both s t mp pp (write64 m.data 83 right) (position p left).data := by
  obtain ⟨t,_,out,eq,read⟩ := stores h left right
  exact ⟨t,by rw [eq,OwnerProof.bumpStep,read,no],out⟩

theorem commit (h : Input s mp pp m p) (left right : Ptr)
    (yes : Transfer.next (word m 101) = some seq) :
    ∃ t, pay mp pp left right s = .ok () t ∧
      Both s t mp pp (parent m right seq).data (position p left).data ∧ t.stackSp = s.stackSp := by
  obtain ⟨t,level,out,eq,read⟩ := stores h left right
  have room := h.ms
  have size := length64 m.data 83 right (by omega)
  have next := leftStep out (StoreImage.word out.left 101 seq (by omega)) (length64 _ _ _ (by omega))
  exact ⟨_,by rw [eq,OwnerProof.bumpStep,read,yes];rfl,next,level⟩

theorem lengths (ms : m.data.length = 1698) (ps : p.data.length = 157) (left right seq : Ptr) :
    (parent m right seq).data.length = 1698 ∧ (position p left).data.length = 157 := by
  have first := length64 m.data 83 right (by omega)
  exact ⟨(length64 _ 101 seq (by rw [first];omega)).trans (first.trans ms),
    (length64 _ 45 left (by omega)).trans ps⟩

theorem values (ms : m.data.length = 1698) (ps : p.data.length = 157)
    (owner : key m 42 = o.account.key) (left right seq : Ptr) :
    OwnerPay.Values o m (parent m right seq) (position p left) 2 seq left right false := by
  have fit : 83+8 ≤ m.data.length := by omega
  have first := length64 m.data 83 right fit
  have next : 101+8 ≤ (write64 m.data 83 right).length := by omega
  obtain ⟨sz,len⟩ := lengths ms ps left right seq
  have same (i : Nat) (lim : i+32 ≤ 83) : key (parent m right seq) i = key m i := by
    simp only [parent,key,disjoint64 _ _ _ next i 32 (.inl (by omega)),disjoint64 _ _ _ fit i 32 (.inl lim)]
  refine ⟨sz,by rw [len];decide,same 10 (by decide),(same 42 (by decide)).trans owner,?_,?_,?_⟩
  · simp only [parent,word,read_write64 _ _ _ next,UInt64.ofNat_toNat]
  · change word (parent m right seq) 83 = right
    simp only [parent,word,disjoint64 _ _ _ next 83 8 (.inl (by decide)),read_write64 _ _ _ fit,UInt64.ofNat_toNat]
  · change word (position p left) 45 = left
    simp only [position,word,read_write64 p.data 45 left (by omega),UInt64.ofNat_toNat]

end Program.ReleasePayStore
