import BankFinalLog

namespace Program.BankFinalClose
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents BankTrace BankAdminAttempt
variable {s t u v : SvmState} {p q d mp ap fp xp pid : Ptr}
open WideMemory Epoch FundingWire FundSettlement FundFinalPlan FundChunk FundEvent FundEventBody FundLedger
open FundClose FundCloseInput
variable {old stop now clock : Ptr} {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundAttempt

theorem run (l : Layout p ap fp xp) (stack : s.stackSp = p)
    (im : FundContext.Images s ap fp xp a f x)
    (inp : FundEpochContext.Input s fp xp stop now (p+16) a f x c)
    (ready : FundContext.Ready a f x) (eq : old.toNat = epoch a)
    (ev : Part s p (header c m a) 45) :
    Quiet s (closeOp p ap fp xp old stop now) := by
  have low := l.base
  have hi := l.cfg
  have endPos := l.acc
  have top := l.space
  have pos : (p+16).toNat = p.toNat+16 := u64_add_ofNat_toNat_noWrap (k := 16) (by omega)
  have q : (p+16+224).toNat = p.toNat+240 := by
    rw [show p+16+224 = p+UInt64.ofNat 240 from FundHeader.atOffset p 224,
      u64_add_ofNat_toNat_noWrap (by omega)]
  have idx : (p+16+208).toNat = p.toNat+224 := by
    rw [show p+16+208 = p+UInt64.ofNat 224 from FundHeader.atOffset p 208,
      u64_add_ofNat_toNat_noWrap (by omega)]
  unfold closeOp
  apply thenQuiet (BankFundIntegral.decide _ _ _ _ _)
  rintro ⟨⟩ u first
  obtain ⟨ok,pre⟩ := (FundEpoch.run inp).committed first
  have ai := (above l stack pre).above im.risk low
  apply thenQuiet (BankFundAttempt.index _ _)
  rintro ⟨⟩ v second
  have post := ((FundIndex.run ai im.riskSize ready ok inp.config (by omega) pre.ticks).committed second).2
  have fr := frame top stack pre post
  have part := FundEventBody.join top stack ev im.riskSize im.fundSize inp.count pre post
  have cfg := fr.above im.fund (by omega)
  apply BankFinalLog.roll cfg im.fundSize inp.window.upper inp.window.range eq (by omega)
  intro w endWord time inc cell
  have data := part.appendWord cell top
  have newIdx := cell.keep post.after (.inr (by rw [enc,width];omega))
  have whole : Frame s w p :=
    ⟨fun j h => (cell.frame j (by unfold inSpanNat;omega)).trans (fr.keep j h),
      cell.write.quiet.trans fr.quiet⟩
  exact BankFinalLog.save l (images l im whole) inp.count data newIdx eq inc time

end Program.BankFinalClose
