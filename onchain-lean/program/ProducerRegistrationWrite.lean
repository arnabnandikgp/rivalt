import ProducerMarginWrite

namespace Program.ProducerRegistrationWrite
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CreateMarginStore (Apart start)
open CreateGrantStore (push full)
open StoreImage (Updated)
open Governance (asBytes)
open ProducerRegistration
open MakerInitRule (part)
variable {s : SvmState} {d : Ptr} {ix : Bytes} {dom o : Raw}

abbrev tag : Ptr := 0x420dd5c7976ac4e7

theorem written {margin producer code msg : Ptr} {m p z : Raw}
    (im : BytesAt s (AccountView.dataPtr d) (Creation.zeros 215))
    (id : BytesAt s (msg+8) (part ix 8 4))
    (sepid : Apart (AccountView.dataPtr d) (msg+8) 215 4)
    (pair : BytesAt s (AccountView.dataPtr margin+10) (asBytes dom.account.key ++ asBytes o.account.key))
    (seppair : Apart (AccountView.dataPtr d) (AccountView.dataPtr margin+10) 215 64)
    (lane : BytesAt s (AccountView.keyPtr margin) (asBytes m.account.key))
    (seplane : Apart (AccountView.dataPtr d) (AccountView.keyPtr margin) 215 32)
    (program : BytesAt s (AccountView.keyPtr producer) (asBytes p.account.key))
    (sepprogram : Apart (AccountView.dataPtr d) (AccountView.keyPtr producer) 215 32)
    (data : BytesAt s (AccountView.keyPtr code) (asBytes z.account.key))
    (sepdata : Apart (AccountView.dataPtr d) (AccountView.keyPtr code) 215 32)
    (hash : BytesAt s (msg+12) (part ix 12 32))
    (sephash : Apart (AccountView.dataPtr d) (msg+12) 215 32)
    (wide : 44 ≤ ix.length) (b : UInt8) :
    ∃ post, ProducerEnroll.writeRegistration d margin producer code msg
      (CreateStore.header s (AccountView.dataPtr d) tag b) = .ok () post ∧
      Updated s post (AccountView.dataPtr d) (registrationData dom o m p z ix b) := by
  have len : (Creation.zeros 215).length = 215 := List.length_replicate
  have lenid : (part ix 8 4).length = 4 := by simp [part];omega
  have lenpair : (asBytes dom.account.key ++ asBytes o.account.key).length = 64 := by simp [asBytes,width]
  have lenlane : (asBytes m.account.key).length = 32 := width ..
  have lenprogram : (asBytes p.account.key).length = 32 := width ..
  have lendata : (asBytes z.account.key).length = 32 := width ..
  have lenhash : (part ix 12 32).length = 32 := by simp [part];omega
  have room : 10 ≤ (Creation.zeros 215).length := by rw [len];decide
  have init := start im room tag b
  have hdr : (encode 8 tag.toNat ++ [7,b]).length = 10 := by simp [width]
  obtain ⟨copyid,hid⟩ := CreateMarginStore.append init id 10 4
    (by rw [hdr];rfl)
    lenid (by decide) (by rw [len];decide) (by rw [len,lenid];exact sepid)
  obtain ⟨copypair,hpair⟩ := CreateMarginStore.append hid pair 14 64
    (by rw [List.length_append,hdr,lenid];rfl)
    lenpair (by decide) (by rw [len];decide) (by rw [len,lenpair];exact seppair)
  obtain ⟨copylane,hlane⟩ := CreateMarginStore.append hpair lane 78 32
    (by rw [List.length_append,List.length_append,hdr,lenid,lenpair];rfl)
    lenlane (by decide) (by rw [len];decide) (by rw [len,lenlane];exact seplane)
  obtain ⟨copyprogram,hprogram⟩ := CreateMarginStore.append hlane program 110 32
    (by rw [List.length_append,List.length_append,List.length_append,hdr,lenid,lenpair,lenlane];rfl)
    lenprogram (by decide) (by rw [len];decide) (by rw [len,lenprogram];exact sepprogram)
  obtain ⟨copydata,hdata⟩ := CreateMarginStore.append hprogram data 142 32
    (by rw [List.length_append,List.length_append,List.length_append,List.length_append,hdr,lenid,lenpair,lenlane,lenprogram];rfl)
    lendata (by decide) (by rw [len];decide) (by rw [len,lendata];exact sepdata)
  obtain ⟨copyhash,hhash⟩ := CreateMarginStore.append hdata hash 174 32
    (by rw [List.length_append,List.length_append,List.length_append,List.length_append,List.length_append,hdr,lenid,lenpair,lenlane,lenprogram,lendata];rfl)
    lenhash (by decide) (by rw [len];decide) (by rw [len,lenhash];exact sephash)
  have word := StoreImage.word hhash.2.data 206 1 (by rw [full hhash,len];decide)
  have epoch := push hhash (by simp [width,lenid,lenhash,asBytes]) (by simp [len,width]) word
  have bit := StoreImage.byte epoch.2.data 214 1 (by rw [full epoch,len];decide)
  have flag := push epoch (by simp [width,lenid,lenhash,asBytes]) (by simp [len]) bit
  have result := ProducerFill.finish flag (by simp [len,width,lenid,lenhash,asBytes])
  simp only [List.append_assoc] at result
  unfold registrationData
  simp only [List.append_assoc]
  refine ⟨_,?_,result⟩
  simp only [ProducerEnroll.writeRegistration,Bind.bind,SolanaM.bind,copyid,copypair,
    copylane,copyprogram,copydata,copyhash]
  rfl

end Program.ProducerRegistrationWrite
