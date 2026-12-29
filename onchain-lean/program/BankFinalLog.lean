import BankFundAttempt

namespace Program.BankFinalLog
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents BankTrace BankAdminAttempt
variable {s t u v : SvmState} {p q d mp ap fp xp pid : Ptr}
open WideMemory Epoch FundingWire FundSettlement FundFinalPlan FundChunk FundEvent FundEventBody FundLedger
open FundClose FundCloseInput
variable {old stop now clock : Ptr} {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundAttempt

/- The last operation follows sysLogData. The pre-log writes preserve
the funding record and its bounded maker count, so carry cannot fail. -/
theorem save {endWord : Ptr} (l : Layout p ap fp xp) (im : FundContext.Images s ap fp xp a f x)
    (count : Wire.read f.data 63 4 ≤ 32) (ev : Part s p (FundLedger.bytes c m a f y) 232)
    (idx : BytesAt s (p+16+208) (enc 16 (index a f y)))
    (eq : old.toNat = epoch a) (inc : epoch a+1 < 2^64)
    (stamp : endWord.toBitVec.toInt = FundFinalPlan.next a f) :
    Quiet s (FundFinalizeWrite.save p ap fp xp old endWord) := by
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
  apply known op b.out.quiet
  apply thenQuiet (BankFundAttempt.risk _ _ _ _)
  rintro ⟨⟩ v done
  obtain ⟨_,w,ai,last⟩ := step.committed done
  obtain ⟨post,yes,_⟩ := FundLedger.commit l im.riskSize im.fund im.fundSize count ev b ai last endWord stamp
  intro code t bad
  rw [yes] at bad
  contradiction

theorem roll {e : Ptr} {k : Ptr → SolanaM Unit}
    (im : BytesAt s fp f.data) (len : f.data.length = 283)
    (lo : (stop.toNat : Int) = int a 205 8) (hi : stop.toNat < 2^63)
    (eq : old.toNat = epoch a) (room : e.toNat+240 ≤ fp.toNat)
    (tail : ∀ t (v : Ptr), v.toBitVec.toInt = FundFinalPlan.next a f → epoch a+1 < 2^64 →
      Chunk s t (e+224) 8 (enc 8 (FundFinalPlan.next a f)) → Quiet t (k v)) :
    Quiet s (FundRoll.roll fp stop old e k) := by
  have top := fp.toNat_lt
  have pos : (e+224).toNat = e.toNat+224 := u64_add_ofNat_toNat_noWrap (k := 224) (by omega)
  unfold FundRoll.roll
  apply known (FundContext.seconds im len) rfl
  apply gate
  intro yes
  obtain ⟨bound,inc⟩ := (FundRoll.guard lo hi eq f).mp yes
  have sign := FundRoll.signed lo hi bound
  have out := FundChunk.word s (e+224) (FundRoll.deadline stop f) (by omega)
  rw [FundRoll.encodeTime _ _ sign] at out
  exact known (show storeU64 e 224 (FundRoll.deadline stop f) s = .ok () _ from rfl)
    out.write.quiet (tail _ _ sign inc out)

end Program.BankFinalLog
