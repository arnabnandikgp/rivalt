import FundLedger

namespace Program.FundFinalizeWrite
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents WideMemory Epoch FundingWire FundSpec FundSettlement FundFinalPlan FundChunk FundEvent FundEventBody FundLedger

def save (p ap fp xp old endWord : Ptr) : SolanaM Unit := do
  FundReset.save xp old
  FundRisk.update ap old endWord (p+16)
  sysLogData p 1
  Fund.carry ap fp endWord

variable {s : SvmState} {p ap fp xp old endWord : Ptr} {m a f x : Raw}
    {c : RiskWire.Clock} {y : Int × Nat}

theorem run (l : Layout p ap fp xp) (im : FundContext.Images s ap fp xp a f x)
    (count : Wire.read f.data 63 4 ≤ 32) (ev : Part s p (FundLedger.bytes c m a f y) 232)
    (idx : BytesAt s (p+16+208) (enc 16 (index a f y)))
    (eq : old.toNat = epoch a) (inc : epoch a+1 < 2^64)
    (stamp : endWord.toBitVec.toInt = FundFinalPlan.next a f) :
    Spec s (save p ap fp xp old endWord) (FundRisk.CanBump a)
      (fun t => Effect s t (p.toNat+256) ap fp xp (result c m a f x y (FundRisk.seq a))) := by
  have lo := l.base
  have mid := l.cfg
  have hi := l.acc
  have pos : (p+16).toNat = p.toNat+16 := u64_add_ofNat_toNat_noWrap (k := 16)
    (by have := l.space;omega)
  have pos2 : (p+16+208).toNat = p.toNat+224 := by
    rw [show p+16+208 = p+UInt64.ofNat 224 from FundHeader.atOffset p 208,
      u64_add_ofNat_toNat_noWrap (by have := l.space;omega)]
  obtain ⟨u,op,b,_⟩ := FundReset.run im.acc im.accSize eq inc
  have src := b.keep idx (.inr (by rw [enc,width];omega))
  have risk := b.keep im.risk (.inr (by rw [im.riskSize];omega))
  have step := FundRisk.run risk im.riskSize src (by omega) eq inc stamp
  unfold save
  apply skip op
  have iff : (FundRisk.CanBump a ∧ True) = FundRisk.CanBump a := propext (and_iff_left trivial)
  rw [← iff]
  apply step.seq
  rintro v _ ⟨w,ai,last⟩
  obtain ⟨post,yes,out⟩ := commit l im.riskSize im.fund im.fundSize count ev b ai last endWord stamp
  exact build yes out

end Program.FundFinalizeWrite
