import CreateGrantClock

namespace Program.CreateGrantStore
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage StoreImage CreateMarginStore

/-! The market id is loaded after the first two copies. Its bytes
must still match the listed market at that point. -/

theorem word32 {s : SvmState} {p : Ptr} {xs : Bytes} (im : BytesAt s p xs)
    (i : Nat) (v : UInt32) (room : i+4 ≤ xs.length) :
    Updated s (s.writeU32 (p+UInt64.ofNat i) v) p (Wire.put xs i (encode 4 v.toNat)) := by
  have fits := im.fits
  have pos : (p+UInt64.ofNat i).toNat = p.toNat+i :=
    u64_add_ofNat_toNat_noWrap (by omega)
  apply StoreImage.put im i (encode 4 v.toNat) (by rw [width]; exact room) (by rw [width]; decide)
  · exact Output.word32 (by rw [MemBytes.readU32_writeU32_self])
  · intro x no
    rw [width] at no
    unfold inSpanNat at no
    exact MemBytes.writeU32_mem_outside _ _ _ _ (by omega) (by omega)
  · rfl

theorem load {s : SvmState} {p : Ptr} {xs : Bytes} (im : BytesAt s p xs)
    (len : xs.length = 4) : encode 4 (s.readU32 p).toNat = xs := by
  apply List.ext_getElem (by rw [width,len])
  intro j hj h
  exact (Output.word32 (s := s) (p := p) rfl j hj).symm.trans (im.data j h)

theorem copyId {s : SvmState} {p mid : Ptr} {xs data : Bytes} (im : BytesAt s p xs)
    (src : BytesAt s mid data) (len : data.length = 4) (i : Nat) (room : i+4 ≤ xs.length) :
    Updated s (s.writeU32 (p+UInt64.ofNat i) (s.readU32 mid)) p (Wire.put xs i data) := by
  have h := word32 im i (s.readU32 mid) room
  rw [load src len] at h
  exact h

theorem push {s t u : SvmState} {p : Ptr} {xs pre data : Bytes} {i : Nat}
    (h : Filled s t p xs pre) (index : pre.length = i)
    (fits : i+data.length ≤ xs.length)
    (next : Updated t u p (Wire.put (pre ++ xs.drop pre.length) i data)) :
    Filled s u p xs (pre ++ data) := by
  rw [index,CreateStore.extend _ _ _ i index,← index,← List.length_append] at next
  have room : (pre ++ data).length ≤ xs.length := by rw [List.length_append,index];exact fits
  refine ⟨room,StoreImage.compose h.2 next ?_⟩
  rw [List.length_append,List.length_drop,List.length_append,List.length_drop]
  have := h.1
  omega

theorem full {s t : SvmState} {p : Ptr} {xs pre : Bytes} (h : Filled s t p xs pre) :
    (pre ++ xs.drop pre.length).length = xs.length := by
  rw [List.length_append,List.length_drop,Nat.add_sub_of_le h.1]

abbrev discriminator : Ptr := 0x9afdf9e918c5db2e
def record (dom key : Key) (market : Bytes) (role b : UInt8) (exp : UInt64) : Bytes :=
  [46,219,197,24,233,249,253,154,7,b] ++ (asBytes dom ++ asBytes key ++ market ++ [role] ++
    encode 8 exp.toNat ++ [1])

def save (d dom msg mid : Ptr) (role b : UInt8) (exp : UInt64) : SolanaM Unit := do
  Create.init d discriminator b
  let p := AccountView.dataPtr d
  memcpy (p+10) dom 32
  memcpy (p+42) msg 32
  storeU32 p 74 (← loadU32 mid 0)
  storeU8 p 78 role
  storeU64 p 79 exp
  storeU8 p 87 1

theorem written {s : SvmState} {d dom msg mid : Ptr} {x y : Key} {market : Bytes}
    (im : BytesAt s (AccountView.dataPtr d) (Creation.zeros 88))
    (domain : BytesAt s dom (asBytes x)) (holder : BytesAt s msg (asBytes y))
    (listed : BytesAt s mid market) (size : market.length = 4)
    (dx : Apart (AccountView.dataPtr d) dom 88 32) (dy : Apart (AccountView.dataPtr d) msg 88 32)
    (dm : Apart (AccountView.dataPtr d) mid 88 4) (role b : UInt8) (exp : UInt64) :
    ∃ post, save d dom msg mid role b exp s = .ok () post ∧
      Updated s post (AccountView.dataPtr d) (record x y market role b exp) := by
  have len : (Creation.zeros 88).length = 88 := List.length_replicate
  have lx : (asBytes x).length = 32 := width ..
  have ly : (asBytes y).length = 32 := width ..
  have room : 10 ≤ (Creation.zeros 88).length := by rw [len];decide
  have init := start im room discriminator b
  have step := (CreateStore.init im room discriminator b).1
  have hdr : (encode 8 discriminator.toNat ++ [7,b]).length = 10 := by simp [width]
  obtain ⟨first,h⟩ := CreateMarginStore.append init domain 10 32 hdr lx (by decide)
    (by rw [len];decide) (by rw [len,lx];exact dx)
  obtain ⟨second,k⟩ := CreateMarginStore.append h holder 42 32
    (by rw [List.length_append,hdr,lx];rfl) ly (by decide)
    (by rw [len];decide) (by rw [len,ly];exact dy)
  have kept := CreateStore.preserved k.2 listed (by rw [full k,len,size];exact dm)
  have write := copyId k.2.data kept size 74 (by rw [full k,len];decide)
  have m := push k (by rw [List.length_append,List.length_append,hdr,lx,ly]) (by rw [size,len];decide) write
  have tag := StoreImage.byte m.2.data 78 role (by rw [full m,len];decide)
  have r := push m (by simp [lx,ly,size,width]) (by simp [len]) tag
  have time := StoreImage.word r.2.data 79 exp (by rw [full r,len];decide)
  have t := push r (by simp [lx,ly,size,width]) (by simp [len,width]) time
  have bit := StoreImage.byte t.2.data 87 1 (by rw [full t,len];decide)
  have flag := push t (by simp [lx,ly,size,width]) (by simp [len]) bit
  have all := flag.2
  rw [List.drop_eq_nil_of_le (by simp [len,lx,ly,size,width]),List.append_nil] at all
  simp only [List.append_assoc] at all
  have eq : encode 8 discriminator.toNat ++ ([7,b] ++ (asBytes x ++ (asBytes y ++
      (market ++ ([role] ++ (encode 8 exp.toNat ++ [1])))))) = record x y market role b exp := by
    simp only [record,List.append_assoc]
    rfl
  rw [eq] at all
  refine ⟨_,?_,all⟩
  · simp only [save,Bind.bind,SolanaM.bind,step,first,second,loadU32,rawLoadU32,UInt64.add_zero]
    rfl

end Program.CreateGrantStore
