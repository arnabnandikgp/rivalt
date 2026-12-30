import FundEventBody

namespace Program.FundLedger
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents WideMemory Epoch FundingWire FundSpec FundSettlement FundFinalPlan FundChunk FundEvent FundEventBody

/-! Only the snapshot, funding record and accumulator change above
the entry stack. The last two stores follow the order in Fund.finish. -/
structure Effect (s t : SvmState) (floor : Nat) (ap fp xp : Ptr) (out : Final) : Prop where
  images : FundContext.Images t ap fp xp out.risk out.fund out.accumulator
  keep : ∀ j : Ptr, floor ≤ j.toNat → ¬ inSpanNat ap 243 j →
    ¬ inSpanNat fp 283 j → ¬ inSpanNat xp 150 j → t.mem j = s.mem j
  trace : traceOf t = traceOf (OwnerTriple.logged s [out.event])

structure Layout (p ap fp xp : Ptr) : Prop where
  base : p.toNat+256 ≤ ap.toNat
  cfg : ap.toNat+243 ≤ fp.toNat
  acc : fp.toNat+283 ≤ xp.toNat

def bytes (c : RiskWire.Clock) (m a f : Raw) (y : Int × Nat) :=
  body c m a f y ++ enc 8 (FundFinalPlan.next a f)

variable {s t u v w : SvmState} {p ap fp xp : Ptr} {m a f x : Raw}
    {c : RiskWire.Clock} {y : Int × Nat} {out : Final}

theorem Effect.lift {low high : Nat} (h : Effect t u low ap fp xp out)
    (le : low ≤ high) (keep : ∀ j : Ptr, high ≤ j.toNat → t.mem j = s.mem j)
    (quiet : traceOf t = traceOf s) : Effect s u high ap fp xp out :=
  ⟨h.images,fun j hi a b d => (h.keep j (Nat.le_trans le hi) a b d).trans (keep j hi),
    h.trace.trans (OwnerEmit.loggedTrace _ quiet)⟩

theorem Layout.space (l : Layout p ap fp xp) : p.toNat+256 < 2^64 :=
  Nat.lt_of_le_of_lt l.base ap.toNat_lt

theorem Layout.endPos (l : Layout p ap fp xp) :
    (p+16+232).toNat = p.toNat+248 := by
  rw [show p+16+232 = p+UInt64.ofNat 248 from FundHeader.atOffset p 232,
    u64_add_ofNat_toNat_noWrap (by have := l.space;omega)]

theorem commit (l : Layout p ap fp xp) (len : a.data.length = 243)
    (fund : BytesAt s fp f.data) (size : f.data.length = 283) (count : Wire.read f.data 63 4 ≤ 32)
    (ev : Part s p (bytes c m a f y) 232)
    (acc : ObserveWrite.Block 150 s t xp (reset a x).data)
    (risk : ObserveWrite.Block 243 t u ap (FundFinalPlan.risk a f y (FundRisk.seq a)).data)
    (last : Chunk u v (p+16+232) 8 (encode 8 (FundRisk.seq a).toNat))
    (endWord : Ptr) (stamp : endWord.toBitVec.toInt = FundFinalPlan.next a f) :
    ∃ post, (do sysLogData p 1; Fund.carry ap fp endWord) v = .ok () post ∧
      Effect s post (p.toNat+256) ap fp xp (result c m a f x y (FundRisk.seq a)) := by
  have low := l.base
  have mid := l.cfg
  have high := l.acc
  have pos := l.endPos
  have pre := (ev.block acc (by omega)).block risk low
  have data := pre.appendWord last l.space
  let log := event c m a f y (FundRisk.seq a)
  let z := OwnerTriple.logged v [log]
  have emit : sysLogData p 1 v = .ok () z := data.emit ap low
  have ai := last.keep risk.out.data (.inl (by omega))
  have fi := last.keep (risk.keep (acc.keep fund (.inr (by omega))) (.inl mid)) (.inl (by omega))
  have xi := last.keep (risk.keep acc.out.data (.inl (by omega))) (.inl (by omega))
  have az : BytesAt z ap (FundFinalPlan.risk a f y (FundRisk.seq a)).data := ⟨ai.fits,ai.data⟩
  have fz : BytesAt z fp f.data := ⟨fi.fits,fi.data⟩
  have xz : BytesAt z xp (reset a x).data := ⟨xi.fits,xi.data⟩
  obtain ⟨post,op,b,_⟩ := FundCarry.run az risk.full fz size count mid endWord
  rw [stamp,FundCarry.same a f y _ len] at b
  have quiet := last.write.quiet.trans (risk.out.quiet.trans acc.out.quiet)
  refine ⟨post,(bind_ok_iff ..).mpr ⟨(),z,emit,op⟩,
    ⟨b.keep az (.inr (by rw [result,risk.full];exact mid)),b.out.data,b.keep xz (.inl high),
      risk.full,b.full,acc.full⟩,?_,b.out.quiet.trans (OwnerEmit.loggedTrace log quiet)⟩
  intro j hi na nf nx
  have logged : z.mem j = v.mem j := rfl
  rw [b.out.frame j (by rw [b.full];exact nf),logged,last.frame j (by unfold inSpanNat;omega),
    risk.out.frame j (by rw [risk.full];exact na),acc.out.frame j (by rw [acc.full];exact nx)]

end Program.FundLedger
