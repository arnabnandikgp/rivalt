import CreateIsoParent

namespace Program.CreateIsoStore
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage StoreImage CreateMarginStore CreateGrantStore

/-! The new position starts with no open legs and a sequence of one.
The bytes between the three fields come from the System allocation. -/

theorem pad {s t : SvmState} {p : Ptr} {n : Nat} {pre : Bytes}
    (h : Filled s t p (Creation.zeros n) pre) (k : Nat) (fits : pre.length + k ≤ n) :
    Filled s t p (Creation.zeros n) (pre ++ Creation.zeros k) := by
  have len : (pre ++ Creation.zeros k).length = pre.length + k := by simp [Creation.zeros]
  refine ⟨by rw [len,Creation.zeros,List.length_replicate];exact fits,?_⟩
  have padding : ((Creation.zeros n).drop pre.length).take k = Creation.zeros k := by
    rw [Creation.zeros,List.drop_replicate,List.take_replicate,Nat.min_eq_left (by omega)]
    rfl
  rw [len,List.append_assoc,← List.drop_drop,← padding,List.take_append_drop]
  exact h.2

abbrev disc : Ptr := 0x3e53b672c047a967
def record (ma : Key) (id : Bytes) (sub : UInt16) (b : UInt8) :=
  [103,169,71,192,114,182,83,62,7,b] ++ (asBytes ma ++ encode 2 sub.toNat ++ Creation.zeros 9 ++
    id ++ Creation.zeros 72 ++ encode 8 1 ++ Creation.zeros 20)

def save (d ma msg mid : Ptr) (b : UInt8) : SolanaM Unit := do
  Create.init d disc b
  let a := AccountView.dataPtr d
  memcpy (a+10) ma 32
  storeU16 a 42 (← loadU16 msg 8)
  storeU32 a 53 (← loadU32 mid 0)
  storeU64 a 129 1

theorem written {s : SvmState} {d ma msg mid : Ptr} {x : Key} {id : Bytes} {sub : UInt16}
    (im : BytesAt s (AccountView.dataPtr d) (Creation.zeros 157))
    (margin : BytesAt s ma (asBytes x)) (terms : BytesAt s (msg+8) (encode 2 sub.toNat))
    (market : BytesAt s mid id) (size : id.length = 4)
    (dx : Apart (AccountView.dataPtr d) ma 157 32)
    (dy : Apart (AccountView.dataPtr d) (msg+8) 157 2)
    (dm : Apart (AccountView.dataPtr d) mid 157 4) (b : UInt8) :
    ∃ post, save d ma msg mid b s = .ok () post ∧
      Updated s post (AccountView.dataPtr d) (record x id sub b) := by
  have len : (Creation.zeros 157).length = 157 := List.length_replicate
  have lx : (asBytes x).length = 32 := width ..
  have room : 10 ≤ (Creation.zeros 157).length := by rw [len];decide
  have init := start im room disc b
  have step := (CreateStore.init im room disc b).1
  have hdr : (encode 8 disc.toNat ++ [7,b]).length = 10 := by simp [width]
  obtain ⟨first,h⟩ := CreateMarginStore.append init margin 10 32 hdr lx (by decide)
    (by rw [len];decide) (by rw [len,lx];exact dx)
  have arg := CreateStore.preserved h.2 terms (by rw [full h,len,width];exact dy)
  have val := OwnerRead.read16 arg 0 (by rw [width];decide)
  rw [show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero,Wire.read,List.drop_zero,
    List.take_of_length_le (by rw [width];decide),roundTrip _ _ sub.toNat_lt] at val
  have set := OwnerDual.half h.2.data 42 sub (by rw [full h,len];decide)
  have sid := push h (by simp [width,lx]) (by rw [width,len];decide) set
  have gap := pad sid 9 (by simp [width,lx])
  have kept := CreateStore.preserved gap.2 market (by rw [full gap,len,size];exact dm)
  have write := copyId gap.2.data kept size 53 (by rw [full gap,len];decide)
  have m := push gap (by simp [width,lx,Creation.zeros]) (by rw [size,len];decide) write
  have space := pad m 72 (by simp [width,lx,Creation.zeros,size])
  have seq := StoreImage.word space.2.data 129 1 (by rw [full space,len];decide)
  have done := push space (by simp [width,lx,Creation.zeros,size]) (by rw [width,len];decide) seq
  have all := done.2
  have tail : (Creation.zeros 157).drop 137 = Creation.zeros 20 := by
    rw [Creation.zeros,List.drop_replicate];rfl
  simp only [List.length_append,List.length_cons,List.length_nil,width,lx,size,
    show (Creation.zeros 9).length = 9 from List.length_replicate,
    show (Creation.zeros 72).length = 72 from List.length_replicate] at all
  simp only [Nat.reduceAdd] at all
  rw [tail,UInt64.toNat_one] at all
  simp only [List.append_assoc] at all
  have eq : encode 8 disc.toNat ++ ([7,b] ++ (asBytes x ++ (encode 2 sub.toNat ++
      (Creation.zeros 9 ++ (id ++ (Creation.zeros 72 ++ (encode 8 1 ++ Creation.zeros 20))))))) =
      record x id sub b := by
    simp only [record,List.append_assoc]
    rfl
  rw [eq] at all
  refine ⟨_,?_,all⟩
  simp only [save,Bind.bind,SolanaM.bind,step,first,loadU16,rawLoadU16,UInt16.toNat_inj.mp val,
    loadU32,rawLoadU32,UInt64.add_zero]
  rfl

end Program.CreateIsoStore
