import FundMarkCopy

namespace Program.FundObservation
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents WideMemory Epoch FundingWire FundSpec FundSettlement FundFinalPlan FundChunk

def params (e tmp period : Ptr) (cap : UInt16) (covered : UInt32) : SolanaM Unit := do
  storeU32 e 118 period.toUInt32
  storeU16 e 122 cap
  storeU32 e 124 covered
  Wide.copy (e+128) tmp

def save (e k tmp period : Ptr) (cap : UInt16) (covered : UInt32) (why : Ptr) : SolanaM Unit := do
  storeU8 e 45 why.toUInt8
  FundMarkCopy.save (e+46) k
  params e tmp period cap covered

def data (cfg : Schedule) (y : Int × Nat) :=
  encode 4 cfg.seconds ++ encode 2 cfg.cap ++ encode 4 y.2 ++ enc 16 y.1

theorem add (p : Ptr) (i n : Nat) :
    p+UInt64.ofNat (i+n) = p+UInt64.ofNat i+UInt64.ofNat n := by
  rw [UInt64.ofNat_add,UInt64.add_assoc]

theorem pos {e : Ptr} (room : e.toNat+208 ≤ 2^64) (i : Nat) (le : i ≤ 192 := by decide) :
    (e+UInt64.ofNat i).toNat = e.toNat+i := u64_add_ofNat_toNat_noWrap (by omega)

variable {s : SvmState} {e k tmp : Ptr} {cap : UInt16} {covered : UInt32} {a f : Raw}
    {y : Int × Nat}

theorem cfg (time : cap.toNat = (config f).cap) (count : covered.toNat = y.2)
    (input : BytesAt s tmp (enc 16 y.1)) (low : tmp.toNat+16 ≤ e.toNat)
    (room : e.toNat+208 ≤ 2^64) :
    ∃ u, params e tmp (FundContext.period f) cap covered s = .ok () u ∧
      Chunk s u (e+118) 26 (data (config f) y) := by
  have pos0 : (e+118).toNat = e.toNat+118 := pos room 118
  have pos1 : (e+122).toNat = e.toNat+122 := pos room 122
  have pos2 : (e+124).toNat = e.toNat+124 := pos room 124
  have pos3 : (e+128).toNat = e.toNat+128 := pos room 128
  have dur : (FundContext.period f).toUInt32.toNat = (config f).seconds := by
    obtain ⟨eq,pr⟩ := FundContext.profile f
    rw [UInt64.toNat_toUInt32,eq,Nat.mod_eq_of_lt (by omega)]
  let v := (FundContext.period f).toUInt32
  let u := s.writeU32 (e+118) v
  let w := u.writeU16 (e+122) cap
  let t := w.writeU32 (e+124) covered
  have d := FundChunk.small s (e+118) v (by omega)
  have h := d.join (FundChunk.half u (e+122) cap (by omega)) (add e 118 4) (by omega)
  have b := h.join (FundChunk.small w (e+124) covered (by omega)) (add e 118 6) (by omega)
  have size : (enc 16 y.1).length = 16 := width ..
  obtain ⟨post,last,result⟩ := FundChunk.copy (p := e+128) (b.keep input (.inr (by omega)))
    size (by unfold Fits;omega)
  have all := b.join result (add e 118 10) (by omega)
  unfold v at all
  rw [dur,time,count] at all
  exact ⟨post,(bind_ok_iff ..).mpr ⟨(),u,rfl,(bind_ok_iff ..).mpr ⟨(),w,rfl,
    (bind_ok_iff ..).mpr ⟨(),t,rfl,last⟩⟩⟩,all⟩

theorem run (time : cap.toNat = (config f).cap) (count : covered.toNat = y.2)
    (input : BytesAt s tmp (enc 16 y.1)) (low : tmp.toNat+16 ≤ e.toNat)
    (room : e.toNat+208 ≤ 2^64) (high : e.toNat+208 ≤ k.toNat)
    (mark : BytesAt s k (field f (offset f) 72)) (size : (field f (offset f) 72).length = 72)
    (a : Raw) :
    ∃ u, save e k tmp (FundContext.period f) cap covered (FundFinalPlan.reason a f y) s = .ok () u ∧
      Chunk s u (e+45) 99 (observation a f y) := by
  have p45 : (e+45).toNat = e.toNat+45 := pos room 45
  have p46 : (e+46).toNat = e.toNat+46 := pos room 46
  have flag := FundChunk.byte s (e+45) (FundFinalPlan.reason a f y).toUInt8
  obtain ⟨v,op,b⟩ := FundMarkCopy.run (p := e+46) (flag.keep mark (.inl (by omega))) size (by omega)
  have head := flag.join b (add e 45 1) (by omega)
  have len : (enc 16 y.1).length = 16 := width ..
  obtain ⟨u,last,w⟩ := cfg time count (head.keep input (.inr (by omega))) low room
  have out := head.join w (add e 45 73) (by omega)
  simp only [data,← List.append_assoc] at out
  exact ⟨u,(bind_ok_iff ..).mpr ⟨(),_,rfl,(bind_ok_iff ..).mpr ⟨(),_,op,last⟩⟩,out⟩

end Program.FundObservation
