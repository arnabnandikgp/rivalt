import LaneStartFund
import ProducerFill

namespace Program.LaneStartWrite
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CreateMarginStore (Apart start)
open CreateGrantStore (push full)
open StoreImage (Updated)
open Governance (asBytes field)
open LaneStartWire

abbrev tag : Ptr := 0x70a4844a5eb5c000

theorem written {s : SvmState} {reg pos dst book price lots : Ptr} {r k ip b a : Raw}
    (im : BytesAt s (AccountView.dataPtr dst) (Creation.zeros 191))
    (market : BytesAt s (AccountView.dataPtr pos+53) (field k 42 4))
    (wide : k.data.length = 83)
    (ident : BytesAt s (AccountView.keyPtr reg) (asBytes r.account.key))
    (capital : BytesAt s (AccountView.keyPtr pos) (asBytes ip.account.key))
    (publication : BytesAt s (AccountView.keyPtr book) (asBytes b.account.key))
    (quote : BytesAt s (AccountView.keyPtr price) (asBytes a.account.key))
    (dr : Apart (AccountView.dataPtr dst) (AccountView.keyPtr reg) 191 32)
    (dk : Apart (AccountView.dataPtr dst) (AccountView.dataPtr pos+53) 191 4)
    (di : Apart (AccountView.dataPtr dst) (AccountView.keyPtr pos) 191 32)
    (db : Apart (AccountView.dataPtr dst) (AccountView.keyPtr book) 191 32)
    (da : Apart (AccountView.dataPtr dst) (AccountView.keyPtr price) 191 32)
    (lb : UInt8) :
    ∃ t, LaneStart.laneData reg pos dst book price lots lb s = .ok () t ∧
      Updated s t (AccountView.dataPtr dst) (laneData r k ip b a lb lots.toNat) := by
  have len : (Creation.zeros 191).length = 191 := List.length_replicate
  have lr : (asBytes r.account.key).length = 32 := width ..
  have lk : (field k 42 4).length = 4 := by simp [field,wide]
  have li : (asBytes ip.account.key).length = 32 := width ..
  have lbk : (asBytes b.account.key).length = 32 := width ..
  have la : (asBytes a.account.key).length = 32 := width ..
  have room : 10 ≤ (Creation.zeros 191).length := by rw [len];decide
  have init := start im room tag lb
  have step := (CreateStore.init im room tag lb).1
  have hdr : (encode 8 tag.toNat ++ [7,lb]).length = 10 := by simp [width]
  obtain ⟨one,h⟩ := CreateMarginStore.append init ident 10 32 hdr lr (by decide)
    (by rw [len];decide) (by rw [len,lr];exact dr)
  obtain ⟨two,j⟩ := CreateMarginStore.append h market 42 4
    (by rw [List.length_append,hdr,lr];rfl) lk (by decide)
    (by rw [len];decide) (by rw [len,lk];exact dk)
  obtain ⟨three,u⟩ := CreateMarginStore.append j capital 46 32
    (by simp only [List.length_append,hdr,lr,lk];rfl) li (by decide)
    (by rw [len];decide) (by rw [len,li];exact di)
  obtain ⟨four,v⟩ := CreateMarginStore.append u publication 78 32
    (by simp only [List.length_append,hdr,lr,lk,li];rfl) lbk (by decide)
    (by rw [len];decide) (by rw [len,lbk];exact db)
  obtain ⟨five,w⟩ := CreateMarginStore.append v quote 110 32
    (by simp only [List.length_append,hdr,lr,lk,li,lbk];rfl) la (by decide)
    (by rw [len];decide) (by rw [len,la];exact da)
  have amount := StoreImage.word w.2.data 142 lots (by rw [full w,len];decide)
  have base := push w (by simp [lr,lk,li,lbk,la,width]) (by simp [len,width]) amount
  have reserved := ProducerFill.skip base 8 (by simp [lr,lk,li,lbk,la,width])
  have depth := StoreImage.word reserved.2.data 158 1 (by rw [full reserved,len];decide)
  have epoch := push reserved (by simp [Creation.zeros,lr,lk,li,lbk,la,width]) (by simp [len,width]) depth
  have seq := StoreImage.word epoch.2.data 166 1 (by rw [full epoch,len];decide)
  have revision := push epoch (by simp [Creation.zeros,lr,lk,li,lbk,la,width]) (by simp [len,width]) seq
  have counters := ProducerFill.skip revision 16 (by simp [Creation.zeros,lr,lk,li,lbk,la,width])
  have bit := StoreImage.byte counters.2.data 190 1 (by rw [full counters,len];decide)
  have active := push counters (by simp [Creation.zeros,lr,lk,li,lbk,la,width]) (by simp [len]) bit
  have result := ProducerFill.finish active (by
    simp only [List.length_append,List.length_replicate,List.length_cons,List.length_nil,
      Creation.zeros,lr,lk,li,lbk,la,width])
  simp only [List.append_assoc] at result
  unfold laneData
  simp only [List.append_assoc]
  refine ⟨_,?_,result⟩
  simp only [LaneStart.laneData,Bind.bind,SolanaM.bind,step,one,two,three,four,five]
  rfl

end Program.LaneStartWrite
