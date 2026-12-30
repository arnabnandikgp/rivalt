import FundRoll

namespace Program.FundRiskWrite
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents WideMemory Epoch FundingWire FundSpec FundSettlement FundFinalPlan FundChunk

def fields (a f : Raw) (y : Int × Nat) :=
  enc 16 (index a f y) ++ encode 8 (epoch a+1) ++ enc 8 (FundFinalPlan.next a f)

def save (p old endWord e : Ptr) : SolanaM Unit := do
  Wide.copy (p+181) (e+208)
  storeU64 p 197 (old+1)
  storeU64 p 205 endWord

variable {s : SvmState} {p e old endWord : Ptr} {a f : Raw} {y : Int × Nat}

theorem run (im : BytesAt s p a.data) (sz : a.data.length = 243)
    (src : BytesAt s (e+208) (enc 16 (index a f y)))
    (eq : old.toNat = epoch a) (inc : epoch a+1 < 2^64)
    (stamp : endWord.toBitVec.toInt = FundFinalPlan.next a f) :
    ∃ t, save p old endWord e s = .ok () t ∧
      ObserveWrite.Block 243 s t p (Wire.put a.data 181 (fields a f y)) ∧
      t.readU64 (p+230) = CashWire.word a 230 ∧ t.stackSp = s.stackSp := by
  have fit := im.fits
  have pos (i : Nat) (ok : i ≤ 230) : (p+UInt64.ofNat i).toNat = p.toNat+i :=
    u64_add_ofNat_toNat_noWrap (by omega)
  have p181 : (p+181).toNat = p.toNat+181 := pos 181 (by decide)
  have p197 : (p+197).toNat = p.toNat+197 := pos 197 (by decide)
  have p205 : (p+205).toNat = p.toNat+205 := pos 205 (by decide)
  have p230 : (p+230).toNat = p.toNat+230 := pos 230 (by decide)
  obtain ⟨u,op,one⟩ := FundChunk.copy (p := p+181) src (width ..) (by unfold Fits;omega)
  let v := u.writeU64 (p+197) (old+1)
  let t := v.writeU64 (p+205) endWord
  have two := one.join (FundChunk.word u (p+197) (old+1) (by omega))
    (FundObservation.add p 181 16) (by omega)
  have out := two.join (FundChunk.word v (p+205) endWord (by omega))
    (FundObservation.add p 181 24) (by omega)
  have post : save p old endWord e s = .ok () t :=
    (bind_ok_iff ..).mpr ⟨(),_,op,(bind_ok_iff ..).mpr ⟨(),v,rfl,rfl⟩⟩
  rw [FundReset.next _ _ eq inc,FundRoll.encodeTime _ _ stamp] at out
  refine ⟨t,post,?_,?_,out.level⟩
  · have size : (fields a f y).length = 32 := out.len
    apply (FundWrite.initial im sz).step 181 (by rw [size];decide)
    exact StoreImage.put im 181 _ (by rw [size,sz];decide) (by rw [size];decide)
      out.write.data.data out.write.frame out.write.quiet
  · refine Eq.trans ?_ (OwnerRead.wordAt im 230 (by omega))
    apply MemBytes.readU64_of_mem_eq (by omega)
    intro j lo hi
    exact out.frame _ (by unfold inSpanNat;omega)

end Program.FundRiskWrite
