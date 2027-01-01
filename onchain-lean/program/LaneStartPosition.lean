import LaneStartWrite

namespace Program.LaneStartPosition
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CreateMarginStore (Apart start Filled)
open CreateGrantStore (push full)
open StoreImage (Updated)
open Governance (asBytes field)
open LaneStartWire
open Creation (zeros)

abbrev tag : Ptr := 0x3e53b672c047a967
def funded (amount : Nat) : Bytes := put (zeros 157) 45 (encode 8 amount)

theorem size (amount : Nat) : (funded amount).length = 157 := by
  unfold funded
  rw [(overwrite _ _ _ (by rw [width,zeros,List.length_replicate];decide)).1,zeros,List.length_replicate]

/-- The first 42 bytes are initialized after funding. The System image
has exactly three zero bytes between the margin link and the cash word. -/
theorem skip {s t : SvmState} {p : Ptr} {pre : Bytes} {amount : Nat}
    (h : Filled s t p (funded amount) pre) (widthPre : pre.length = 42) :
    Filled s t p (zeros 157) (pre ++ [0,0,0] ++ encode 8 amount) := by
  have eq : (funded amount).drop 42 = [0,0,0] ++ encode 8 amount ++ (zeros 157).drop 53 := by
    rw [funded,put,width,zeros,List.take_replicate]
    change ((List.replicate 45 (0:UInt8) ++ encode 8 amount) ++ _).drop _ = _
    rw [List.append_assoc,List.drop_append_of_le_length (by rw [List.length_replicate];decide),
      List.drop_replicate,List.append_assoc]
    rfl
  have img := h.2
  rw [widthPre,eq] at img
  refine ⟨by simp [widthPre,width,zeros],?_⟩
  have widthOut : (pre ++ [0,0,0] ++ encode 8 amount).length = 53 := by simp [widthPre,width]
  rw [widthOut]
  simpa only [List.append_assoc] using img

theorem written {s : SvmState} {ma market pos : Ptr} {m k : Raw} {amount : Nat}
    (im : BytesAt s (AccountView.dataPtr pos) (funded amount))
    (margin : BytesAt s (AccountView.keyPtr ma) (asBytes m.account.key))
    (id : BytesAt s (AccountView.dataPtr market+42) (field k 42 4))
    (wide : k.data.length = 83)
    (dm : Apart (AccountView.dataPtr pos) (AccountView.keyPtr ma) 157 32)
    (dk : Apart (AccountView.dataPtr pos) (AccountView.dataPtr market+42) 157 4)
    (pb : UInt8) :
    ∃ t, LaneStart.positionData ma market pos pb s = .ok () t ∧
      Updated s t (AccountView.dataPtr pos) (positionData m k pb amount) := by
  have len := size amount
  have lm : (asBytes m.account.key).length = 32 := width ..
  have lk : (field k 42 4).length = 4 := by simp [field,wide]
  have room : 10 ≤ (funded amount).length := by rw [len];decide
  have init := start im room tag pb
  have step := (CreateStore.init im room tag pb).1
  have hdr : (encode 8 tag.toNat ++ [7,pb]).length = 10 := by simp [width]
  obtain ⟨one,h⟩ := CreateMarginStore.append init margin 10 32 hdr lm (by decide)
    (by rw [len];decide) (by rw [len,lm];exact dm)
  have paid := skip h (by rw [List.length_append,hdr,lm])
  have lz : (zeros 157).length = 157 := List.length_replicate
  obtain ⟨two,v⟩ := CreateMarginStore.append paid id 53 4
    (by simp [width,lm]) lk (by decide) (by rw [lz];decide) (by rw [lz,lk];exact dk)
  have clear := ProducerFill.skip v 72 (by simp [width,lm,lk])
  have generation := StoreImage.word clear.2.data 129 1 (by rw [full clear,lz];decide)
  have fresh := push clear (by simp [zeros,width,lm,lk]) (by simp [lz,width]) generation
  have rest := ProducerFill.skip fresh 20 (by simp [zeros,width,lm,lk])
  have out := ProducerFill.finish rest (by
    simp only [List.length_append,List.length_replicate,List.length_cons,List.length_nil,
      zeros,lm,lk,width])
  simp only [List.append_assoc] at out
  unfold positionData
  simp only [List.append_assoc]
  refine ⟨_,?_,out⟩
  simp only [LaneStart.positionData,Bind.bind,SolanaM.bind,step,one,two]
  rfl

end Program.LaneStartPosition
