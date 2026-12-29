import BankEpochGuard

namespace Program.BankRollCode
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

open WideMemory Epoch FundSettlement FundFinalPlan FundChunk FundEvent FundEventBody FundLedger
open FundClose FundCloseInput

theorem save {endWord : Ptr} (l : Layout p ap fp xp) (im : FundContext.Images s ap fp xp a f x)
    (count : Wire.read f.data 63 4 ≤ 32) (ev : Part s p (FundLedger.bytes c m a f y) 232)
    (idx : BytesAt s (p+16+208) (enc 16 (index a f y)))
    (eq : old.toNat = epoch a) (inc : epoch a+1 < 2^64)
    (stamp : endWord.toBitVec.toInt = FundFinalPlan.next a f) :
    outcome (FundFinalizeWrite.save p ap fp xp old endWord s) =
      letI : Decidable (FundRisk.CanBump a) := by unfold FundRisk.CanBump;infer_instance
      if FundRisk.CanBump a then none else some 6010 := by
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
  unfold FundFinalizeWrite.save
  apply BankGateCode.read op
  letI : Decidable (FundRisk.CanBump a) := by unfold FundRisk.CanBump;infer_instance
  have first := classified step (BankIntegralCode.counter _ _ _ _)
  refine Eq.trans ?_ Option.or_none
  apply BankFundOutcome.carry first
  intro v done
  obtain ⟨_,w,ai,last⟩ := step.committed done
  obtain ⟨post,yes,_⟩ := FundLedger.commit l im.riskSize im.fund im.fundSize count ev b ai last endWord stamp
  exact BankGateCode.success yes

theorem roll {e : Ptr} {result : Option Ptr} {k : Ptr → SolanaM Unit}
    (im : BytesAt s fp f.data) (len : f.data.length = 283)
    (lo : (stop.toNat : Int) = int a 205 8) (hi : stop.toNat < 2^63)
    (eq : old.toNat = epoch a) (room : e.toNat+240 ≤ fp.toNat)
    (tail : ∀ t (v : Ptr), v.toBitVec.toInt = FundFinalPlan.next a f → epoch a+1 < 2^64 →
      Chunk s t (e+224) 8 (enc 8 (FundFinalPlan.next a f)) → outcome (k v t) = result) :
    outcome (FundRoll.roll fp stop old e k s) =
      if FundFinalPlan.next a f < 2^63 ∧ epoch a+1 < 2^64 then result else some 6010 := by
  have top := fp.toNat_lt
  have pos : (e+224).toNat = e.toNat+224 := u64_add_ofNat_toNat_noWrap (k := 224) (by omega)
  unfold FundRoll.roll
  apply BankGateCode.read (FundContext.seconds im len)
  apply BankGateCode.gateThen (FundRoll.guard lo hi eq f)
  rintro ⟨bound,inc⟩
  have sign := FundRoll.signed lo hi bound
  have out := FundChunk.word s (e+224) (FundRoll.deadline stop f) (by omega)
  rw [FundRoll.encodeTime _ _ sign] at out
  exact BankGateCode.read (show storeU64 e 224 (FundRoll.deadline stop f) s = .ok () _ from rfl)
    (tail _ _ sign inc out)

end Program.BankRollCode
