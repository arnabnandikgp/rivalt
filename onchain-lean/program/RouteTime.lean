import RouteIdentity

namespace Program.RouteTime
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind)
open RouteRule (Judges wordLoad)
variable {s : SvmState} {p m r d gen slot now : Ptr} {ix : Bytes} {ma record risk : Raw}

theorem current (im : BytesAt s p ix) (len : 96 ≤ ix.length)
    (mi : BytesAt s m ma.data) (ml : 109 ≤ ma.data.length)
    (ri : BytesAt s r record.data) (rl : 124 ≤ record.data.length) :
    Judges s (RouteCheck.current p m r gen) (RouteRule.Current ix ma record gen) := by
  have parent : (s.readU64 (p+64)).toNat = Wire.read ix 64 8 := read64 im 64 (by omega)
  have before : (s.readU64 (m+101)).toNat = Wire.read ma.data 101 8 := read64 mi 101 ml
  have seq : (s.readU64 (p+72)).toNat = Wire.read ix 72 8 := read64 im 72 (by omega)
  have live : (s.readU64 (r+108)).toNat = Wire.read record.data 108 8 := read64 ri 108 (by omega)
  have generation : (s.readU64 (p+80)).toNat = Wire.read ix 80 8 := read64 im 80 (by omega)
  have nonce : (s.readU64 (p+88)).toNat = Wire.read ix 88 8 := read64 im 88 len
  have next : (s.readU64 (r+116)).toNat = Wire.read record.data 116 8 := read64 ri 116 rl
  have nz : gen ≠ 0 ↔ 0 < gen.toNat := by rw [ne_eq,← UInt64.toNat_inj,UInt64.toNat_zero];omega
  constructor
  all_goals
    intro h
    rw [RouteCheck.current,bind (wordLoad ..),bind (wordLoad ..),bind (wordLoad ..),
      bind (wordLoad ..),bind (wordLoad ..),bind (wordLoad ..),bind (wordLoad ..)]
    simp only [SolanaM.require,Bool.and_eq_true,beq_iff_eq,bne_iff_ne,nz,← UInt64.toNat_inj,
      parent,before,seq,live,generation,nonce,next,and_assoc]
    unfold RouteRule.Current at h
    first | rw [ite_eq_left h]; rfl | rw [ite_eq_right h]; rfl

theorem recent (seen published slot now : Ptr) :
    (now < 0x8000000000000000 ∧ Fund.fresh seen published slot now 4000 600 = true) ↔
      RouteRule.Recent seen.toNat slot.toNat published.toBitVec.toInt now.toBitVec.toInt := by
  have pos : now < 0x8000000000000000 ↔ now.toNat < 2^63 := UInt64.lt_iff_toNat_lt
  rw [pos]
  by_cases hz : now.toNat < 2^63
  · rw [and_iff_right hz,FundFresh.age _ _ _ _ _ _ hz]
    rfl
  · rw [iff_false_intro hz,false_and,false_iff]
    have bound := now.toNat_lt
    unfold RouteRule.Recent
    rw [BitVec.toInt_eq_toNat_cond now.toBitVec,UInt64.toNat_toBitVec]
    omega

theorem window (im : BytesAt s p ix) (len : 112 ≤ ix.length)
    (ri : BytesAt s d risk.data) (rl : 213 ≤ risk.data.length) :
    Judges s (RouteCheck.window p d slot now)
      (RouteRule.Window ix risk slot.toNat now.toBitVec.toInt) := by
  have expires : (s.readU64 (p+96)).toNat = Wire.read ix 96 8 := read64 im 96 (by omega)
  have stop : s.readU64 (p+104) = PlaceTerms.word ix 104 := PlaceTerms.atWord im 104 len
  have seen : (s.readU64 (d+119)).toNat = Wire.read risk.data 119 8 := read64 ri 119 (by omega)
  have published : s.readU64 (d+127) = word risk 127 := OwnerRead.wordAt ri 127 (by omega)
  have due : s.readU64 (d+205) = word risk 205 := OwnerRead.wordAt ri 205 rl
  let c := decide (slot < s.readU64 (p+96)) && Fund.signedLess now (s.readU64 (p+104)) &&
    Fund.signedLess now (s.readU64 (d+205)) && decide (now < 0x8000000000000000) &&
    Fund.fresh (s.readU64 (d+119)) (s.readU64 (d+127)) slot now 4000 600
  have h : RouteRule.Judges s (SolanaM.require c 6025)
      (RouteRule.Window ix risk slot.toNat now.toBitVec.toInt) := by
    apply RouteRule.requireOnly
    simp only [c,Bool.and_eq_true,decide_eq_true_eq,FundFresh.less,and_assoc,recent,
      stop,seen,published,due,RouteRule.Window]
    simp only [UInt64.lt_iff_toNat_lt,expires]
  constructor
  all_goals
    intro ok
    rw [RouteCheck.window,bind (wordLoad ..),bind (wordLoad ..),bind (wordLoad ..),
      bind (wordLoad ..),bind (wordLoad ..)]
    first | exact h.pass ok | exact h.deny ok

end Program.RouteTime
