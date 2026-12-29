import BankFinalClose

namespace Program.BankFinalStage
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents BankTrace BankAdminAttempt
variable {s t u v : SvmState} {p q d mp ap fp xp pid : Ptr}
open WideMemory Epoch FundingWire FundSettlement FundFinalPlan FundChunk FundEvent FundEventBody FundLedger
open FundClose FundCloseInput
variable {old stop now clock : Ptr} {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundAttempt

theorem afterClock {s : SvmState} {mp ap fp xp old p clock : Ptr} {m a f x : Raw} {c : RiskWire.Clock}
    (im : FundContext.Images s ap fp xp a f x) (market : BytesAt s mp m.data)
    (ms : m.data.length = 83) (cfg : FundConfig.Valid f) (count : Wire.read f.data 63 4 ≤ 32)
    (ready : FundContext.Ready a f x) (eq : old.toNat = epoch a)
    (l : Layout p ap fp xp) (room : 136 ≤ p.toNat)
    (mh : p.toNat+256 ≤ mp.toNat) (bp : p.toNat+256 ≤ clock.toNat)
    (top : clock.toNat+40 ≤ 2^64) (clockData : ObserveTime.Values s clock c) :
    Quiet {s with stackSp := p} (do
        FundHeader.write mp p clock old (FundContext.stop s ap) (s.readU64 (clock+32))
        closeOp p ap fp xp old (FundContext.stop s ap) (s.readU64 (clock+32))) := by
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
  exact known op chunk.write.quiet (BankFinalClose.run l stack post inp ready eq headerPart)

variable {s : SvmState} {mp ap fp xp old : Ptr} {m a f x : Raw} {c : RiskWire.Clock}
    (h : Input s mp ap fp xp m a f x c)

theorem wordThen {k : Ptr → SolanaM Unit} {i : Ptr}
    (h : Quiet s (k (s.readU64 (p+i)))) : Quiet s (loadU64 p i >>= k) :=
  known rfl rfl h

theorem reserve {k : Ptr → SolanaM Unit}
    (op : stackAlloc 256 s = .ok p t) (tail : Quiet t (k p)) :
    Quiet s (stackAlloc 256 >>= k) := by
  have trace : traceOf t = traceOf s := by
    obtain ⟨_,rfl⟩ := (stackAlloc_ok_iff ..).mp op
    rfl
  exact known op trace tail

include h in
theorem run (ready : FundContext.Ready a f x) (eq : old.toNat = epoch a) :
    Quiet (stamp s) (FundCloseStage.stage mp ap fp xp old (clk s)) := by
  obtain ⟨cp,bp,room,l⟩ := space h
  obtain ⟨im,market⟩ := stamped h
  have rd := (FundCloseInput.read h).2
  have := h.mh
  have := s.stackSp.toNat_lt
  have allocOp : stackAlloc 256 (stamp s) = .ok (buf s) (alloc s) :=
    (stackAlloc_ok_iff ..).mpr ⟨by rw [show (stamp s).stackSp = clk s from rd.sp];rfl,rfl⟩
  unfold FundCloseStage.stage
  apply wordThen (p := clk s) (i := 32)
  apply wordThen (p := ap) (i := 205)
  apply reserve allocOp
  have tail := afterClock im market h.ms h.cfg h.count ready eq l room (by omega) (by omega)
    (by omega) rd.data
  exact tail

end Program.BankFinalStage
