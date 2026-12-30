import FundFinalizeWrite

namespace Program.FundClose
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents WideMemory Epoch FundingWire FundSpec FundSettlement FundFinalPlan FundChunk FundEvent FundEventBody FundLedger

def closeOp (p ap fp xp old stop now : Ptr) : SolanaM Unit := do
  Fund.decideEpoch fp xp stop now (p+16)
  FundIndex.update ap (p+16)
  FundRoll.roll fp stop old (p+16) (FundFinalizeWrite.save p ap fp xp old)

def CanClose (c : RiskWire.Clock) (a f x : Raw) (y : Int × Nat) :=
  DecisionOk c a f x y ∧ Portfolio.within (index a f y) scale = true ∧
    (FundFinalPlan.next a f < 2^63 ∧ epoch a+1 < 2^64) ∧ FundRisk.CanBump a

variable {s t : SvmState} {p ap fp xp old stop now : Ptr} {m a f x : Raw}
    {c : RiskWire.Clock} {y : Int × Nat}

theorem above (l : Layout p ap fp xp) (eq : s.stackSp = p)
    (first : FundDecisionWrite.Effect s t (p+16) a f y) : Frame s t p := by
  have top := l.space
  have pos : (p+16+45).toNat = p.toNat+61 := by
    rw [show p+16+45 = p+UInt64.ofNat 61 from FundHeader.atOffset p 45,
      u64_add_ofNat_toNat_noWrap (by omega)]
  have endPos : (p+16+160).toNat = p.toNat+176 := by
    rw [show p+16+160 = p+UInt64.ofNat 176 from FundHeader.atOffset p 160,
      u64_add_ofNat_toNat_noWrap (by omega)]
  refine ⟨?_,first.quiet⟩
  intro j hi
  exact first.keep j (by rw [eq];omega) (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)

theorem images (l : Layout p ap fp xp) (im : FundContext.Images s ap fp xp a f x)
    (fr : Frame s t p) : FundContext.Images t ap fp xp a f x := by
  have := l.base
  have := l.cfg
  have := l.acc
  exact ⟨fr.above im.risk l.base,fr.above im.fund (by omega),fr.above im.acc (by omega),
    im.riskSize,im.fundSize,im.accSize⟩

theorem run (l : Layout p ap fp xp) (stack : s.stackSp = p)
    (im : FundContext.Images s ap fp xp a f x)
    (inp : FundEpochContext.Input s fp xp stop now (p+16) a f x c)
    (ready : FundContext.Ready a f x) (eq : old.toNat = epoch a)
    (ev : Part s p (header c m a) 45) :
    Spec s (closeOp p ap fp xp old stop now) (CanClose c a f x (FundEpoch.total a f x))
      (fun t => Effect s t (p.toNat+256) ap fp xp
        (result c m a f x (FundEpoch.total a f x) (FundRisk.seq a))) := by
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
  unfold closeOp CanClose
  apply (FundEpoch.run inp).seq
  intro u ok pre
  have ai := (above l stack pre).above im.risk low
  apply (FundIndex.run ai im.riskSize ready ok inp.config (by omega) pre.ticks).seq
  intro v _ post
  have fr := frame top stack pre post
  have part := FundEventBody.join top stack ev im.riskSize im.fundSize inp.count pre post
  have cfg := fr.above im.fund (by omega)
  apply FundRoll.run cfg im.fundSize inp.window.upper inp.window.range eq (by omega)
  intro w endWord time inc cell
  have data := part.appendWord cell top
  have newIdx := cell.keep post.after (.inr (by rw [enc,width];omega))
  have whole : Frame s w p :=
    ⟨fun j h => (cell.frame j (by unfold inSpanNat;omega)).trans (fr.keep j h),
      cell.write.quiet.trans fr.quiet⟩
  apply (FundFinalizeWrite.run l (images l im whole) inp.count data newIdx eq inc time).map Iff.rfl
  exact fun _ _ effect => effect.lift (Nat.le_refl _) whole.keep whole.quiet

end Program.FundClose
