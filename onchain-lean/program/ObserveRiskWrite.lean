import ObserveRisk
import CreateIsoStore
import RegisterWrite

namespace Program.ObserveRiskWrite
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage StoreImage CreateMarginStore CreateGrantStore ObserveRisk

/-! Initialize the 243-byte snapshot from an empty allocation.
Use the published revision of the linked market state. -/

abbrev disc : UInt64 := 0x0daa795200b17e82

def save (dst d m mp sp : Ptr) (cap : UInt16) (b : UInt8) (next : UInt64) : SolanaM Unit := do
  Create.init dst disc b
  let a := AccountView.dataPtr dst
  storeU8 a 10 1
  memcpy (a+11) d 32
  memcpy (a+43) m 32
  storeU32 a 75 (← loadU32 mp 42)
  storeU16 a 167 cap
  storeU64 a 169 (← loadU64 sp 42)
  storeU64 a 205 next
  storeU64 a 214 1

theorem load64 {s : SvmState} {p : Ptr} {xs : Bytes} (im : BytesAt s p xs)
    (len : xs.length = 8) : encode 8 (s.readU64 p).toNat = xs := by
  apply List.ext_getElem (by rw [width,len])
  intro j hj h
  exact (Output.word64 (s := s) (p := p) rfl j hj).symm.trans (im.data j h)

theorem copy64 {s : SvmState} {p q : Ptr} {xs data : Bytes} (im : BytesAt s p xs)
    (src : BytesAt s q data) (len : data.length = 8) (i : Nat) (room : i+8 ≤ xs.length) :
    Updated s (s.writeU64 (p+UInt64.ofNat i) (s.readU64 q)) p (Wire.put xs i data) := by
  have h := StoreImage.word im i (s.readU64 q) room
  rw [write64,load64 src len] at h
  exact h

theorem written {s : SvmState} {dst kd km mp sp : Ptr} {d m st : Raw}
    (zero : BytesAt s (AccountView.dataPtr dst) (Creation.zeros 243))
    (dom : BytesAt s kd (asBytes d.account.key)) (market : BytesAt s km (asBytes m.account.key))
    (mid : BytesAt s (mp+42) (field m 42 4)) (ms : (field m 42 4).length = 4)
    (rev : BytesAt s (sp+42) (field st 42 8)) (ss : (field st 42 8).length = 8)
    (ad : Apart (AccountView.dataPtr dst) kd 243 32)
    (am : Apart (AccountView.dataPtr dst) km 243 32)
    (ai : Apart (AccountView.dataPtr dst) (mp+42) 243 4)
    (ar : Apart (AccountView.dataPtr dst) (sp+42) 243 8)
    (cap : UInt16) (b : UInt8) (next : UInt64) :
    ∃ post, save dst kd km mp sp cap b next s = .ok () post ∧
      Updated s post (AccountView.dataPtr dst) (ObserveRisk.record d m st cap b next.toNat) := by
  have len : (Creation.zeros 243).length = 243 := List.length_replicate
  have ld : (asBytes d.account.key).length = 32 := width ..
  have lm : (asBytes m.account.key).length = 32 := width ..
  have room : 10 ≤ (Creation.zeros 243).length := by rw [len];decide
  have init := start zero room disc b
  have first := (CreateStore.init zero room disc b).1
  have set := StoreImage.byte init.2.data 10 1 (by rw [full init,len];decide)
  have h := push init (by simp [width]) (by simp [len]) set
  obtain ⟨cp1,h1⟩ := CreateMarginStore.append h dom 11 32 (by simp [width]) ld (by decide)
    (by rw [len];decide) (by rw [ld,len];exact ad)
  obtain ⟨cp2,h2⟩ := CreateMarginStore.append h1 market 43 32 (by simp [width,ld]) lm (by decide)
    (by rw [len];decide) (by rw [lm,len];exact am)
  have ident := CreateStore.preserved h2.2 mid (by rw [full h2,len,ms];exact ai)
  have id := copyId h2.2.data ident ms 75 (by rw [full h2,len];decide)
  have h3 := push h2 (by simp [width,ld,lm]) (by rw [ms,len];decide) id
  have h4 := CreateIsoStore.pad h3 88 (by simp [width,ld,lm,ms])
  have limit := OwnerDual.half h4.2.data 167 cap (by rw [full h4,len];decide)
  have h5 := push h4 (by simp [width,ld,lm,ms,Creation.zeros]) (by rw [width,len];decide) limit
  have curr := CreateStore.preserved h5.2 rev (by rw [full h5,len,ss];exact ar)
  have terms := copy64 h5.2.data curr ss 169 (by rw [full h5,len];decide)
  have h6 := push h5 (by simp [width,ld,lm,ms,Creation.zeros]) (by rw [ss,len];decide) terms
  have h7 := CreateIsoStore.pad h6 28 (by simp [width,ld,lm,ms,ss,Creation.zeros])
  have time := StoreImage.word h7.2.data 205 next (by rw [full h7,len];decide)
  have h8 := push h7 (by simp [width,ld,lm,ms,ss,Creation.zeros]) (by rw [width,len];decide) time
  have h9 := CreateIsoStore.pad h8 1 (by simp [width,ld,lm,ms,ss,Creation.zeros])
  have seq := StoreImage.word h9.2.data 214 1 (by rw [full h9,len];decide)
  have done := push h9 (by simp [width,ld,lm,ms,ss,Creation.zeros]) (by rw [width,len];decide) seq
  have all := done.2
  have tail : (Creation.zeros 243).drop 222 = Creation.zeros 21 := by
    rw [Creation.zeros,List.drop_replicate];rfl
  simp only [List.length_append,List.length_cons,List.length_nil,width,ld,lm,ms,ss,
    show (Creation.zeros 88).length = 88 from List.length_replicate,
    show (Creation.zeros 28).length = 28 from List.length_replicate,
    show (Creation.zeros 1).length = 1 from List.length_replicate,Nat.reduceAdd] at all
  rw [tail,UInt64.toNat_one] at all
  rw [show UInt64.ofNat 10 = 10 by rfl] at cp1 cp2
  refine ⟨_,?_,by simp only [ObserveRisk.record,List.append_assoc] at all ⊢;exact all⟩
  · simp only [save,Bind.bind,SolanaM.bind,first,cp1,cp2,storeU8,rawStoreU8,loadU32,rawLoadU32]
    rfl

end Program.ObserveRiskWrite
