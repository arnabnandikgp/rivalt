import FundBuffer

namespace Program.FundSampleEmit
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents EventBuffer FundBuffer

abbrev tag : Ptr := 0x4bd4e46358ca507f

def payload (reporter market risk fund acc : Raw) (ix slotBytes rateBytes : Bytes) :=
  encode 8 tag.toNat ++ [7] ++
  (market.data.drop 42).take 4 ++
  asBytes reporter.account.key ++
  (acc.data.drop 42).take 16 ++
  slotBytes ++
  (acc.data.drop 58).take 8 ++
  (ix.drop 24).take 16 ++
  (ix.drop 88).take 16 ++
  (ix.drop 120).take 16 ++
  (ix.drop 104).take 16 ++
  (risk.data.drop 135).take 16 ++
  (risk.data.drop 79).take 40 ++
  (fund.data.drop 55).take 8 ++
  (ix.drop 136).take 32 ++
  rateBytes ++
  (acc.data.drop 98).take 4 ++
  (acc.data.drop 82).take 16

def emit (p r m a f x ix out : Ptr) : SolanaM Unit := do
  (do storeU32 (p+16) 9 (← loadU32 m 42))
  memcpy (p+16+13) (AccountView.keyPtr r) 32
  memcpy (p+16+45) (x+42) 16
  (do storeU64 (p+16) 61 (← loadU64 (out+72) 0))
  (do storeU64 (p+16) 69 (← loadU64 x 58))
  memcpy (p+16+77) (ix+24) 16
  memcpy (p+16+93) (ix+88) 16
  memcpy (p+16+109) (ix+120) 16
  memcpy (p+16+125) (ix+104) 16
  memcpy (p+16+141) (a+135) 16
  memcpy (p+16+157) (a+79) 40
  (do storeU64 (p+16) 197 (← loadU64 f 55))
  memcpy (p+16+205) (ix+136) 32
  memcpy (p+16+237) out 48
  (do storeU32 (p+16) 285 (← loadU32 x 98))
  memcpy (p+16+289) (x+82) 16
  sysLogData p 1

theorem parts (r m a f x ix out : Ptr) :
    Fund.emitSample r m a f x ix out = (do
      let p ← header 328 305 tag
      emit p r m a f x ix out) := by
  have slot : loadU64 (out+72) 0 = loadU64 out 72 := by
    funext s
    simp only [loadU64,rawLoadU64,UInt64.add_zero]
  simp only [Fund.emitSample,header,emit,GovernRole.assoc,CreateInvoke.pureBind,tag,slot]

structure Input (s : SvmState) (r m a f x i out : Ptr)
    (reporter market risk fund acc : Raw) (ix slotBytes rateBytes : Bytes) : Prop where
  reporterInput : Source s (AccountView.keyPtr r) (asBytes reporter.account.key)
  marketInput : Source s m market.data
  riskInput : Source s a risk.data
  fundInput : Source s f fund.data
  accInput : Source s x acc.data
  instruction : Source s i ix
  slot : Source s (out+72) slotBytes
  rate : Source s out rateBytes
  marketSize : market.data.length = 83
  riskSize : risk.data.length = 243
  fundSize : fund.data.length = 283
  accSize : acc.data.length = 150
  instructionSize : ix.length = 168
  slotSize : slotBytes.length = 8
  rateSize : rateBytes.length = 48
  room : 328 ≤ s.stackSp.toNat

variable {s : SvmState} {r m a f x i out : Ptr} {reporter market risk fund acc : Raw}
    {ix slotBytes rateBytes : Bytes}

theorem run (h : Input s r m a f x i out reporter market risk fund acc ix slotBytes rateBytes) :
    ∃ t, Fund.emitSample r m a f x i out s = .ok () t ∧
      GovernEmit.Emits s t (payload reporter market risk fund acc ix slotBytes rateBytes) := by
  let p := s.stackSp-328
  obtain ⟨s0,first,b0⟩ := startHeader s 328 305 tag (by decide) (by decide) h.room
  obtain ⟨s1,op1,b1⟩ := b0.small h.marketInput 42 (by rw [h.marketSize];decide)
  obtain ⟨s2,op2,b2⟩ := b1.copy h.reporterInput 32 (by simp [asBytes,width])
  obtain ⟨s3,op3,b3⟩ := b2.field h.accInput 42 16 (by rw [h.accSize];decide)
  obtain ⟨s4,op4,b4⟩ := b3.word h.slot 0 (by rw [h.slotSize];decide)
  obtain ⟨s5,op5,b5⟩ := b4.word h.accInput 58 (by rw [h.accSize];decide)
  obtain ⟨s6,op6,b6⟩ := b5.field h.instruction 24 16 (by rw [h.instructionSize];decide)
  obtain ⟨s7,op7,b7⟩ := b6.field h.instruction 88 16 (by rw [h.instructionSize];decide)
  obtain ⟨s8,op8,b8⟩ := b7.field h.instruction 120 16 (by rw [h.instructionSize];decide)
  obtain ⟨s9,op9,b9⟩ := b8.field h.instruction 104 16 (by rw [h.instructionSize];decide)
  obtain ⟨s10,op10,b10⟩ := b9.field h.riskInput 135 16 (by rw [h.riskSize];decide)
  obtain ⟨s11,op11,b11⟩ := b10.field h.riskInput 79 40 (by rw [h.riskSize];decide)
  obtain ⟨s12,op12,b12⟩ := b11.word h.fundInput 55 (by rw [h.fundSize];decide)
  obtain ⟨s13,op13,b13⟩ := b12.field h.instruction 136 32 (by rw [h.instructionSize];decide)
  obtain ⟨s14,op14,b14⟩ := b13.copy h.rate 48 h.rateSize
  obtain ⟨s15,op15,b15⟩ := b14.small h.accInput 98 (by rw [h.accSize];decide)
  obtain ⟨s16,op16,b16⟩ := b15.field h.accInput 82 16 (by rw [h.accSize];decide)
  have slot : (slotBytes.drop 0).take 8 = slotBytes := by
    rw [List.drop_zero,List.take_of_length_le (Nat.le_of_eq h.slotSize)]
  have final : Prefix 328 s s16 p (descriptor p 305 ++
      payload reporter market risk fund acc ix slotBytes rateBytes) 305 := by
    simp only [payload,List.append_assoc]
    simp only [headerBytes,slot,List.append_assoc] at b16
    exact b16
  have n := final.length
  rw [List.length_append,show (descriptor p 305).length = 16 by simp [descriptor,width]] at n
  have last := finishAt 305 (by decide) final.frame
    (by change _ = 305;omega)
  refine ⟨_,?_,OwnerEmit.loggedTrace _ final.frame.trace,final.frame.keeps⟩
  rw [parts]
  refine (bind_ok_iff ..).mpr ⟨_,_,first,?_⟩
  unfold emit
  refine (bind_ok_iff ..).mpr ⟨(),_,op1,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op2,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op3,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op4,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op5,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op6,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op7,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op8,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op9,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op10,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op11,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op12,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op13,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op14,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op15,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op16,?_⟩
  exact last

end Program.FundSampleEmit
