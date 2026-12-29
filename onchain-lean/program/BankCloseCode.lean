import BankRollCode

namespace Program.BankCloseCode
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

open WideMemory Epoch FundSettlement FundFinalPlan FundChunk FundEvent FundEventBody FundLedger
open FundClose FundCloseInput

def expected (c : RiskWire.Clock) (a f x : Raw) : Option Ptr :=
  letI : Decidable (FundRisk.CanBump a) := by unfold FundRisk.CanBump;infer_instance
  (BankEpochGuard.expected c a f x).or
    ((if Portfolio.within (index a f (FundEpoch.total a f x)) scale = true
      then (none : Option Ptr) else some 6032).or
      (if FundFinalPlan.next a f < 2^63 ∧ epoch a+1 < 2^64 then
        if FundRisk.CanBump a then none else some 6010
      else some 6010))

theorem run (l : Layout p ap fp xp) (stack : s.stackSp = p)
    (im : FundContext.Images s ap fp xp a f x)
    (inp : FundEpochContext.Input s fp xp stop now (p+16) a f x c)
    (ready : FundContext.Ready a f x) (eq : old.toNat = epoch a)
    (ev : Part s p (header c m a) 45) :
    outcome (closeOp p ap fp xp old stop now s) = expected c a f x := by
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
  unfold closeOp expected
  apply BankFundOutcome.carry (BankEpochGuard.decideEpoch inp)
  intro u first
  obtain ⟨ok,pre⟩ := (FundEpoch.run inp).committed first
  have ai := (above l stack pre).above im.risk low
  have update := FundIndex.run ai im.riskSize ready ok inp.config (by omega) pre.ticks
  apply BankFundOutcome.carry (classified update (BankIntegralCode.index _ _))
  intro v second
  have post := (update.committed second).2
  have fr := frame top stack pre post
  have part := FundEventBody.join top stack ev im.riskSize im.fundSize inp.count pre post
  have cfg := fr.above im.fund (by omega)
  apply BankRollCode.roll cfg im.fundSize inp.window.upper inp.window.range eq (by omega)
  intro w endWord time inc cell
  have data := part.appendWord cell top
  have newIdx := cell.keep post.after (.inr (by rw [enc,width];omega))
  have whole : Frame s w p :=
    ⟨fun j h => (cell.frame j (by unfold inSpanNat;omega)).trans (fr.keep j h),
      cell.write.quiet.trans fr.quiet⟩
  exact BankRollCode.save l (images l im whole) inp.count data newIdx eq inc time

end Program.BankCloseCode
