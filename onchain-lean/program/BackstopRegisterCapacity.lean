import BackstopRegisterRule
import LaneStartWrite

namespace Program.BackstopRegisterCapacity
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open CreateMarginStore (Apart start)
open CreateGrantStore (push full)
open StoreImage (Updated)
open Governance (asBytes field)
open BackstopRegisterRule

abbrev tag : Ptr := 0x12de1c2710f6f5cd

theorem written {s : SvmState} {reg pos dst ix : Ptr} {msg : Bytes} {f : Fixed}
    (im : BytesAt s (AccountView.dataPtr dst) (Creation.zeros 127))
    (market : BytesAt s (AccountView.dataPtr pos+53) (field f.m.raw 42 4))
    (wide : 83 ≤ f.m.raw.data.length)
    (ident : BytesAt s (AccountView.keyPtr reg) (asBytes f.root.raw.account.key))
    (capital : BytesAt s (AccountView.keyPtr pos) (asBytes f.pos.raw.account.key))
    (units : BytesAt s (ix+20) ((msg.drop 20).take 8))
    (limits : BytesAt s (ix+28) ((msg.drop 28).take 16)) (length : 44 ≤ msg.length)
    (dr : Apart (AccountView.dataPtr dst) (AccountView.keyPtr reg) 127 32)
    (dk : Apart (AccountView.dataPtr dst) (AccountView.dataPtr pos+53) 127 4)
    (di : Apart (AccountView.dataPtr dst) (AccountView.keyPtr pos) 127 32)
    (db : Apart (AccountView.dataPtr dst) (ix+20) 127 8)
    (da : Apart (AccountView.dataPtr dst) (ix+28) 127 16)
    (lb : UInt8) :
    ∃ t, BackstopRegister.capData reg pos dst ix lb s = .ok () t ∧
      Updated s t (AccountView.dataPtr dst) (capacity msg f lb) := by
  have len : (Creation.zeros 127).length = 127 := List.length_replicate
  have lr : (asBytes f.root.raw.account.key).length = 32 := width ..
  have lk : (field f.m.raw 42 4).length = 4 := by simp [field];omega
  have li : (asBytes f.pos.raw.account.key).length = 32 := width ..
  have lbk : ((msg.drop 20).take 8).length = 8 := by simp;omega
  have la : ((msg.drop 28).take 16).length = 16 := by simp;omega
  have room : 10 ≤ (Creation.zeros 127).length := by rw [len];decide
  have init := start im room tag lb
  have step := (CreateStore.init im room tag lb).1
  have hdr : (encode 8 tag.toNat ++ [7,lb]).length = 10 := by simp [width]
  obtain ⟨one,h⟩ := CreateMarginStore.append init ident 10 32 hdr lr (by decide)
    (by rw [len];decide) (by rw [len,lr];exact dr)
  obtain ⟨two,j⟩ := CreateMarginStore.append h capital 42 32
    (by rw [List.length_append,hdr,lr];rfl) li (by decide)
    (by rw [len];decide) (by rw [len,li];exact di)
  obtain ⟨three,u⟩ := CreateMarginStore.append j market 74 4
    (by simp only [List.length_append,hdr,lr,li];rfl) lk (by decide)
    (by rw [len];decide) (by rw [len,lk];exact dk)
  obtain ⟨four,v⟩ := CreateMarginStore.append u units 78 8
    (by simp only [List.length_append,hdr,lr,lk,li];rfl) lbk (by decide)
    (by rw [len];decide) (by rw [len,lbk];exact db)
  have gap := ProducerFill.skip v 8 (by simp [lr,lk,li,lbk,width])
  obtain ⟨five,w⟩ := CreateMarginStore.append gap limits 94 16
    (by simp [lr,li,lk,lbk,width,Creation.zeros]) la (by decide)
    (by rw [len];decide) (by rw [len,la];exact da)
  have expiry := ProducerFill.skip w 8 (by simp [Creation.zeros,lr,lk,li,lbk,la,width])
  have bit := StoreImage.byte expiry.2.data 118 1 (by rw [full expiry,len];decide)
  have active := push expiry (by simp [Creation.zeros,lr,lk,li,lbk,la,width]) (by simp [len]) bit
  have seq := StoreImage.word active.2.data 119 1 (by rw [full active,len];decide)
  have revision := push active (by simp [Creation.zeros,lr,lk,li,lbk,la,width]) (by simp [len,width]) seq
  have result := ProducerFill.finish revision (by
    simp only [List.length_append,List.length_replicate,List.length_cons,List.length_nil,
      Creation.zeros,lr,lk,li,lbk,la,width])
  simp only [List.append_assoc] at result
  unfold capacity
  simp only [List.append_assoc]
  refine ⟨_,?_,result⟩
  simp only [BackstopRegister.capData,Bind.bind,SolanaM.bind,step,one,two,three,four,five]
  rfl

end Program.BackstopRegisterCapacity
