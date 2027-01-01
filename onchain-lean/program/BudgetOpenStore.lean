import BudgetOpen
import FundChunk
import CreateLayoutEntry

namespace Program.BudgetOpenStore
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage StoreImage
open CreateMarginStore (Apart start)
open BudgetOpen

abbrev limits (cap : UInt64) (stress : UInt16) :=
  0 < cap.toNat ∧ stress.toNat ≤ 10000

def terms (cap : UInt64) (stress : UInt16) : Bytes :=
  encode 8 cap.toNat ++ encode 2 stress.toNat

theorem size (cap : UInt64) (stress : UInt16) : (terms cap stress).length = 10 := by
  simp [terms,width]

theorem step {s : SvmState} {msg : Ptr} {cap : UInt64} {stress : UInt16}
    (h : BytesAt s (msg+8) (terms cap stress)) :
    validate msg s = if limits cap stress then .ok () s else .err 6011 s := by
  have first := OwnerImage.read64 h 0 (by rw [size];decide)
  have second := OwnerRead.read16 h 8 (by rw [size];decide)
  have one : Wire.read (terms cap stress) 0 8 = cap.toNat := by
    have eq : ((terms cap stress).drop 0).take 8 = encode 8 cap.toNat := rfl
    rw [Wire.read,eq,roundTrip _ _ cap.toNat_lt]
  have two : Wire.read (terms cap stress) 8 2 = stress.toNat := by
    have eq : ((terms cap stress).drop 8).take 2 = encode 2 stress.toNat := rfl
    rw [Wire.read,eq,roundTrip _ _ stress.toNat_lt]
  rw [one,show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero] at first
  rw [two,UInt64.add_assoc,show (8:Ptr)+UInt64.ofNat 8 = 16 by rfl] at second
  simp only [validate,loadU64,loadU16,rawLoadU64,rawLoadU16,Bind.bind,SolanaM.bind,
    UInt64.toNat_inj.mp first,UInt16.toNat_inj.mp second,SolanaM.require,
    Bool.and_eq_true,decide_eq_true_eq]
  split
  next good => rw [ite_eq_left (show limits cap stress from good)];rfl
  next bad => rw [ite_eq_right (show ¬ limits cap stress from bad)];rfl

abbrev accountTag : Ptr := 0x462906f4ce9d4e28

def record (market : Key) (args : Bytes) (b : UInt8) :=
  [40,78,157,206,244,6,41,70,7,b] ++ asBytes market ++ args ++
    encode 8 1 ++ encode 8 0 ++ encode 8 1

theorem tail (pre : Bytes) (n : pre.length = 52) :
    write64 (write64 (pre ++ (Creation.zeros 76).drop pre.length) 52 1) 68 1 =
      pre ++ encode 8 1 ++ encode 8 0 ++ encode 8 1 := by
  have first : write64 (pre ++ (Creation.zeros 76).drop pre.length) 52 1 =
      (pre ++ encode 8 1 ++ encode 8 0) ++ (Creation.zeros 76).drop 68 := by
    rw [n,write64,CreateStore.extend _ _ _ 52 n,width]
    simp only [List.append_assoc]
    rfl
  have last : (pre ++ encode 8 1 ++ encode 8 0).length = 68 := by simp [n,width]
  rw [first,write64,CreateStore.extend _ _ _ 68 last,width]
  simp only [List.append_assoc]
  rfl

theorem written {s : SvmState} {d m msg : Ptr} {market : Key} {args : Bytes}
    (im : BytesAt s (AccountView.dataPtr d) (Creation.zeros 76))
    (key : BytesAt s m (asBytes market)) (input : BytesAt s msg args)
    (alen : args.length = 10)
    (left : Apart (AccountView.dataPtr d) m 76 32)
    (right : Apart (AccountView.dataPtr d) msg 76 10) (b : UInt8) :
    ∃ post, save d m msg b s = .ok () post ∧
      FundChunk.Chunk s post (AccountView.dataPtr d) 76 (record market args b) := by
  have len : (Creation.zeros 76).length = 76 := List.length_replicate
  have plen : (asBytes market).length = 32 := width ..
  have room : 10 ≤ (Creation.zeros 76).length := by rw [len];decide
  have init := start im room accountTag b
  have action := (CreateStore.init im room accountTag b).1
  have hdr : (encode 8 accountTag.toNat ++ [7,b]).length = 10 := by simp [width]
  obtain ⟨first,h⟩ := CreateMarginStore.append init key 10 32 hdr plen (by decide)
    (by rw [len];decide) (by rw [len,plen];exact left)
  obtain ⟨second,k⟩ := CreateMarginStore.append h input 42 10
    (by rw [List.length_append,hdr,plen];rfl) alen (by decide)
    (by rw [len];decide) (by rw [len,alen];exact right)
  let prefixBytes := encode 8 accountTag.toNat ++ [7,b] ++ asBytes market ++ args
  have plen' : prefixBytes.length = 52 := by
    unfold prefixBytes
    rw [List.length_append,List.length_append,hdr,plen,alen]
  have full : (prefixBytes ++ (Creation.zeros 76).drop prefixBytes.length).length = 76 := by
    rw [List.length_append,List.length_drop,len,plen']
  have one := StoreImage.word k.2.data 52 1 (by rw [full];decide)
  have len1 := length64 _ 52 1 (by rw [full];decide)
  have two := StoreImage.word one.data 68 1 (by rw [len1,full];decide)
  have len2 := length64 _ 68 1 (by rw [len1,full];decide)
  have all := StoreImage.compose (StoreImage.compose k.2 one len1.symm) two len2.symm
  rw [tail prefixBytes plen'] at all
  refine ⟨_,?_,⟨by simp [record,alen,asBytes,width],all,rfl⟩⟩
  simp only [save,Bind.bind,SolanaM.bind,action,first,second]
  rfl

end Program.BudgetOpenStore
