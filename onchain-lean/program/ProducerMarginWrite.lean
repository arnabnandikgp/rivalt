import ProducerFill

namespace Program.ProducerMarginWrite
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CreateMarginStore (Apart start)
open CreateGrantStore (push full)
open StoreImage (Updated)
open Governance (asBytes)
open ProducerRegistration
open MakerInitRule (part)
variable {s : SvmState} {d : Ptr} {ix : Bytes} {dom o : Raw}

theorem written {domain owner msg : Ptr}
    (im : BytesAt s (AccountView.dataPtr d) (Creation.zeros 1698))
    (x : BytesAt s (AccountView.keyPtr domain) (asBytes dom.account.key))
    (y : BytesAt s (AccountView.keyPtr owner) (asBytes o.account.key))
    (id : BytesAt s (msg+8) (part ix 8 4)) (wide : 12 ≤ ix.length)
    (dx : Apart (AccountView.dataPtr d) (AccountView.keyPtr domain) 1698 32)
    (dy : Apart (AccountView.dataPtr d) (AccountView.keyPtr owner) 1698 32)
    (di : Apart (AccountView.dataPtr d) (msg+8) 1698 4) (b : UInt8) :
    ∃ post, ProducerEnroll.writeMargin d domain owner msg b s = .ok () post ∧
      Updated s post (AccountView.dataPtr d) (marginData dom o ix b) := by
  have len : (Creation.zeros 1698).length = 1698 := List.length_replicate
  have lx : (asBytes dom.account.key).length = 32 := width ..
  have ly : (asBytes o.account.key).length = 32 := width ..
  have lid : (part ix 8 4).length = 4 := by simp [part];omega
  have room : 10 ≤ (Creation.zeros 1698).length := by rw [len];decide
  have init := start im room CreateMarginStore.tag b
  have step := (CreateStore.init im room CreateMarginStore.tag b).1
  have hdr : (encode 8 CreateMarginStore.tag.toNat ++ [7,b]).length = 10 := by simp [width]
  obtain ⟨first,h⟩ := CreateMarginStore.append init x 10 32 hdr lx (by decide)
    (by rw [len];decide) (by rw [len,lx];exact dx)
  obtain ⟨second,k⟩ := CreateMarginStore.append h y 42 32
    (by rw [List.length_append,hdr,lx];rfl) ly (by decide)
    (by rw [len];decide) (by rw [len,ly];exact dy)
  obtain ⟨third,m⟩ := CreateMarginStore.append k id 74 4
    (by rw [List.length_append,List.length_append,hdr,lx,ly];rfl) lid (by decide)
    (by rw [len];decide) (by rw [len,lid];exact di)
  have gap := ProducerFill.skip m 1 (by simp [width,lx,ly,lid])
  have bit := StoreImage.byte gap.2.data 79 1 (by rw [full gap,len];decide)
  have flag := push gap (by simp [Creation.zeros,width,lx,ly,lid]) (by simp [len]) bit
  have rest := ProducerFill.skip flag 21 (by simp [Creation.zeros,width,lx,ly,lid])
  have word := StoreImage.word rest.2.data 101 1 (by rw [full rest,len];decide)
  have epoch := push rest (by simp [Creation.zeros,width,lx,ly,lid]) (by simp [len,width]) word
  have result := ProducerFill.finish (ProducerFill.skip epoch 1589
    (by simp [Creation.zeros,width,lx,ly,lid])) (by
      simp only [List.length_append,List.length_cons,List.length_nil,Creation.zeros,
        List.length_replicate,width,lx,ly,lid])
  simp only [List.append_assoc] at result
  unfold marginData
  simp only [List.append_assoc]
  refine ⟨_,?_,result⟩
  · simp only [ProducerEnroll.writeMargin,Bind.bind,SolanaM.bind,step,first,second,third]
    rfl

end Program.ProducerMarginWrite
