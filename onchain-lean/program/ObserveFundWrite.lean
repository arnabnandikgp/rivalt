import ObserveFundBank

namespace Program.ObserveFundWrite
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage StoreImage ObserveTerms ObserveFundHost

def save (a f msg n next : Ptr) : SolanaM Unit := do
  memcpy (f+42) (msg+8) (25+4*n)
  storeU8 a 10 2
  storeU64 a 205 next

theorem parts (st a f msg n : Ptr) :
    Observe.initializeTerms st a f msg n =
      (validate st a msg n >>= save a f msg n) := by
  simp only [validate,before,ObserveRisk.readTime,after,GovernRole.assoc]
  rfl

theorem payload {s : SvmState} {msg n : Ptr} {ix : Bytes}
    (form : Form ix n) (bytes : BytesAt s msg ix) :
    BytesAt s (msg+8) (ix.drop 8) := by
  have bound := bytes.fits
  have size := form.size
  have off : (msg+8).toNat = msg.toNat+8 := u64_add_ofNat_toNat_noWrap (k := 8) (by omega)
  refine ⟨by rw [List.length_drop];omega,?_⟩
  intro i hi
  have fit : 8+i < ix.length := by rw [List.length_drop] at hi;omega
  rw [UInt64.add_assoc,show (8:Ptr)+UInt64.ofNat i = UInt64.ofNat (8+i) from
    (UInt64.ofNat_add 8 i).symm,bytes.data (8+i) fit,List.getElem_drop]

theorem copied {s : SvmState} {msg n p : Ptr} {ix : Bytes} {m : Raw} {b : UInt8}
    (form : Form ix n) (cap : n.toNat ≤ 32) (bytes : BytesAt s msg ix)
    (im : BytesAt s p (ObserveFundRecord.record m b false)) (sep : p.toNat+283 ≤ msg.toNat) :
    ∃ t, memcpy (p+42) (msg+8) (25+4*n) s = .ok () t ∧
      Updated s t p (data m b ix n) ∧ (data m b ix n).length = 283 := by
  have size := form.size
  have count : (25+4*n).toNat = 25+4*n.toNat := by
    rw [UInt64.toNat_add,UInt64.toNat_mul,show (4:Ptr).toNat = 4 by rfl,
      show (25:Ptr).toNat = 25 by rfl]
    omega
  have len : (ix.drop 8).length = (25+4*n).toNat := by rw [List.length_drop];omega
  have span : (ObserveFundRecord.record m b false).length = 283 := ObserveFundRecord.size ..
  have off : (msg+8).toNat = msg.toNat+8 :=
    u64_add_ofNat_toNat_noWrap (k := 8) (by have := bytes.fits;omega)
  obtain ⟨call,out⟩ := CreateStore.copy im (payload form bytes) 42 _ len (by omega)
    (by omega) (.inl (by omega))
  have eq : Wire.put (ObserveFundRecord.record m b false) 42 (ix.drop 8) = data m b ix n := by
    rw [Wire.put,ObserveFundRecord.record,List.take_left' (ObserveFundRecord.widthHeader ..),
      ← List.drop_drop,List.drop_left' (ObserveFundRecord.widthHeader ..),Creation.zeros,List.drop_replicate]
    change _ ++ List.replicate (241-(ix.drop 8).length) _ = _
    rw [show 241-(ix.drop 8).length = 88+4*(32-n.toNat) by omega]
    rfl
  rw [eq] at out
  refine ⟨_,call,out,?_⟩
  rw [data,List.length_append,List.length_append,ObserveFundRecord.widthHeader,
    Creation.zeros,List.length_replicate]
  omega

theorem written {s : SvmState} {ap fp msg n : Ptr} {ix : Bytes} {m a : Raw} {b : UInt8} {e : Env}
    (form : Form ix n) (cap : n.toNat ≤ 32) (bytes : BytesAt s msg ix)
    (im : BytesAt s fp (ObserveFundRecord.record m b false))
    (risk : BytesAt s ap a.data) (sz : a.data.length = 243)
    (order : ap.toNat+243 ≤ fp.toNat) (sep : fp.toNat+283 ≤ msg.toNat)
    (small : deadline e ix < 2^63) :
    ∃ post, save ap fp msg n (UInt64.ofNat (deadline e ix)) s = .ok () post ∧
      OwnerDual.Both s post ap fp (change a e ix).data (data m b ix n) ∧
      (change a e ix).data.length = 243 ∧ (data m b ix n).length = 283 := by
  obtain ⟨t,copy,out,len⟩ := copied form cap bytes im sep
  have size : (ObserveFundRecord.record m b false).length = 283 := ObserveFundRecord.size ..
  have base := OwnerDual.start risk im (by omega)
  have h := OwnerDual.rightStep base out (len.trans size.symm)
  have flag := StoreImage.byte h.left 10 2 (by omega)
  have eq := (overwrite a.data [2] 10 (by simp;omega)).1
  have main := OwnerDual.leftStep h flag eq
  have time := StoreImage.word main.left 205 (UInt64.ofNat (deadline e ix)) (by omega)
  have last := length64 (Wire.put a.data 10 [2]) 205 (UInt64.ofNat (deadline e ix)) (by omega)
  have final := OwnerDual.leftStep main time last
  have length := last.trans (eq.trans sz)
  rw [write64,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)] at final length
  refine ⟨_,?_,final,length,len⟩
  simp only [save,Bind.bind,SolanaM.bind,copy]
  rfl

end Program.ObserveFundWrite
