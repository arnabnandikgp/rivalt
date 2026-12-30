import BankCloseCode

namespace Program.BankStageCode
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

open WideMemory Epoch FundSettlement FundFinalPlan FundChunk FundEvent FundEventBody FundLedger
open FundClose FundCloseInput

theorem afterClock {s : SvmState} {mp ap fp xp old p clock : Ptr} {m a f x : Raw} {c : RiskWire.Clock}
    (im : FundContext.Images s ap fp xp a f x) (market : BytesAt s mp m.data)
    (ms : m.data.length = 83) (cfg : FundConfig.Valid f) (count : Wire.read f.data 63 4 ≤ 32)
    (ready : FundContext.Ready a f x) (eq : old.toNat = epoch a)
    (l : Layout p ap fp xp) (room : 136 ≤ p.toNat)
    (mh : p.toNat+256 ≤ mp.toNat) (bp : p.toNat+256 ≤ clock.toNat)
    (top : clock.toNat+40 ≤ 2^64) (clockData : ObserveTime.Values s clock c) :
    outcome ((do
        FundHeader.write mp p clock old (FundContext.stop s ap) (s.readU64 (clock+32))
        closeOp p ap fp xp old (FundContext.stop s ap) (s.readU64 (clock+32))) {s with stackSp := p}) =
      BankCloseCode.expected c a f x := by
  have pair := FundHeaderData.epochBytes im.risk im.riskSize eq
  have mi : BytesAt {s with stackSp := p} mp m.data := ⟨market.fits,market.data⟩
  have clkData : ObserveTime.Values {s with stackSp := p} clock c := ⟨clockData.slot,clockData.now⟩
  obtain ⟨u,op,chunk⟩ := FundHeader.run (p := p) mi (by rw [ms];decide)
    mh bp top clkData clockData.now pair
  have fr : Frame s u p :=
    ⟨fun j hi => chunk.frame j (by unfold inSpanNat;omega),chunk.write.quiet⟩
  have stack : u.stackSp = p := chunk.level
  have post := images l im fr
  have headerPart : Part u p (header c m a) 45 := by
    have len := chunk.len
    simp only [FundHeader.data,List.length_append,EventBuffer.descriptor,width] at len
    exact ⟨chunk.write.data,by omega⟩
  have w := im.window ready
  have topBuf := l.space
  have pos : (p+16).toNat = p.toNat+16 :=
    u64_add_ofNat_toNat_noWrap (k := 16) (by omega)
  have lo := l.base
  have mid := l.cfg
  have hi := l.acc
  have inp : FundEpochContext.Input u fp xp (FundContext.stop s ap) (s.readU64 (clock+32)) (p+16) a f x c :=
    ⟨cfg,post.fund,post.acc,post.fundSize,post.accSize,count,by rw [stack];exact room,
      by rw [stack];omega,by omega,by omega,clockData.now,
      (FundContext.profile f).1,(FundContext.profile f).2,w.1,w.2.1,w.2.2⟩
  exact BankGateCode.read op (BankCloseCode.run l stack post inp ready eq headerPart)

variable {s : SvmState} {mp ap fp xp old : Ptr} {m a f x : Raw} {c : RiskWire.Clock}
    (h : Input s mp ap fp xp m a f x c)

include h in
theorem run (ready : FundContext.Ready a f x) (eq : old.toNat = epoch a) :
    outcome (FundFinish.timed mp ap fp xp old s) = BankCloseCode.expected c a f x := by
  have op : FundFinish.timed mp ap fp xp old s = FundCloseStage.stage mp ap fp xp old (clk s) (stamp s) :=
    FundSampleRoute.readThen (FundCloseStage.stage mp ap fp xp old) (FundCloseInput.read h).1
  rw [op]
  obtain ⟨cp,bp,room,l⟩ := space h
  obtain ⟨im,market⟩ := stamped h
  have rd := (FundCloseInput.read h).2
  have := h.mh
  have := s.stackSp.toNat_lt
  have allocOp : stackAlloc 256 (stamp s) = .ok (buf s) (alloc s) :=
    (stackAlloc_ok_iff ..).mpr ⟨by rw [show (stamp s).stackSp = clk s from rd.sp];rfl,rfl⟩
  unfold FundCloseStage.stage
  apply BankGateCode.read (show loadU64 (clk s) 32 (stamp s) = .ok _ (stamp s) from rfl)
  apply BankGateCode.read (show loadU64 ap 205 (stamp s) = .ok _ (stamp s) from rfl)
  apply BankGateCode.read allocOp
  exact afterClock im market h.ms h.cfg h.count ready eq l room (by omega) (by omega)
    (by omega) rd.data

end Program.BankStageCode
