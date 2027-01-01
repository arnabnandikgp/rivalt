import BackstopRegisterRule
import LaneStartPosition

namespace Program.BackstopRegisterPosition
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open CreateMarginStore (Apart start Filled)
open CreateGrantStore (push full)
open StoreImage (Updated)
open Governance (asBytes field)
open LaneStartWire
open Creation (zeros)

open LaneStartPosition
theorem written {s : SvmState} {ma market pos : Ptr} {m k : Raw} {amount : Nat}
    (im : BytesAt s (AccountView.dataPtr pos) (funded amount))
    (margin : BytesAt s (AccountView.keyPtr ma) (asBytes m.account.key))
    (id : BytesAt s (AccountView.dataPtr market+42) (field k 42 4))
    (wide : 83 ≤ k.data.length)
    (dm : Apart (AccountView.dataPtr pos) (AccountView.keyPtr ma) 157 32)
    (dk : Apart (AccountView.dataPtr pos) (AccountView.dataPtr market+42) 157 4)
    (pb : UInt8) :
    ∃ t, LaneStart.positionData ma market pos pb s = .ok () t ∧
      Updated s t (AccountView.dataPtr pos) (positionData m k pb amount) := by
  have len := size amount
  have lm : (asBytes m.account.key).length = 32 := width ..
  have lk : (field k 42 4).length = 4 := by simp [field];omega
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

end Program.BackstopRegisterPosition
