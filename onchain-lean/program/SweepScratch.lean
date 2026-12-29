import SweepLater

namespace Program.SweepScratch
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Portfolio
open CollectDistribution CollectCharge CollectSerialized CollectProgress CollectPair CollectMask CollectView
open CollectPrefix CollectRows CollectBudgetPass CollectBefore CollectPayEnd CollectPayPaid CashAccountsRead CashEntry
open CollectFunding CollectPoolLocator WithdrawBuffers
variable {s t u base : SvmState} {ctx a r l cur : Ptr} {e : Env} {dir : RiskWire.Directory} {c : Context}
    {st out : Cross.Stage} {keys : RiskWire.Keys} {i total prior : Nat}
    {x : Row} {xs rows : List Row} {f : Custody.State} {d : Layout} {p : Slots} {b : Book}
    {entries : List Raw} {used : List Key}

open WideMemory CollectDebit

structure Retained (s t : SvmState) (ctx r : Ptr) : Prop where
  below : t.stackSp.toNat ≤ s.stackSp.toNat
  cost : s.stackSp.toNat ≤ t.stackSp.toNat+368
  keep : ∀ j : Ptr, ctx.toNat ≤ j.toNat → j.toNat < 0x400000000 →
    (j.toNat < ctx.toNat+24 ∨ (ctx.toNat+80 ≤ j.toNat ∧ j.toNat < ctx.toNat+96) ∨
      r.toNat+80 ≤ j.toNat) → t.mem j = s.mem j

theorem carry (low : 0x400000000 ≤ a.toNat)
    (room : r.toNat+80 ≤ 0x400000000) (gap : ctx.toNat+160 ≤ r.toNat)
    (paid : Paid s ctx prior)
    (h : CollectPair.Inputs s ctx a r l e c st keys i x total prior f)
    (op : CollectPair.source s ctx a r l i = .ok () t)
    (ok : host e c st keys x total prior = some out) :
    Retained s t ctx r ∧ Paid t ctx (prior+(due x).toNat) := by
  rcases h with flat | ⟨used,row⟩
  · obtain ⟨v,run,write,sp⟩ := CollectPair.free flat ctx l
    rw [op] at run
    cases run
    have keep (j : Ptr) (lt : j.toNat < 0x400000000) : t.mem j = s.mem j :=
      write.frame j (by unfold inSpanNat;omega)
    rw [flat.empty,Int.toNat_zero,Nat.add_zero]
    have first : (ctx+128).toNat = ctx.toNat+128 := u64_add_ofNat_toNat_noWrap (k := 128) (by omega)
    have last : (ctx+144).toNat = ctx.toNat+144 := u64_add_ofNat_toNat_noWrap (k := 144) (by omega)
    have word : t.readU64 (ctx+144) = s.readU64 (ctx+144) :=
      MemBytes.readU64_of_mem_eq (by omega) (fun j _ lt => keep j (by omega))
    exact ⟨⟨by rw [sp];omega,by rw [sp];omega,fun j _ lt _ => keep _ lt⟩,
      (WideMemory.unchanged (by unfold Fits;omega) (fun j _ lt => keep j (by omega))).trans paid.ticks,
      by rw [word,paid.charged]⟩
  have pos : 0 < (paymentAt total prior x).pool := by
    have := row.before.quote.pos
    change 0 < due x
    omega
  obtain ⟨pool,seq,sel,valid,fit,_⟩ := (CollectShardHost.paid pos out).mp ok
  obtain ⟨acc,v,y,run,im,_,fr,found,applied⟩ := CollectRowReceipt.posted row sel valid fit
  unfold CollectPair.source at op
  rw [op] at run
  cases run
  have layout := (CollectCarry.position row.before fr im (row.size _ sel) valid
    (CollectRowReceipt.incoming row sel found)).layout
  have sep := row.before.margin.high
  have poolLow := layout.pool
  have dep := fr.level
  have start := row.before.below
  obtain ⟨_,_,_,_,_,_,_,_,_,charged,_,depth⟩ := CollectRowFinal.receipt row ok op
  refine ⟨⟨by omega,by omega,?_⟩,charged⟩
  obtain ⟨_,recpt,write⟩ := applied.effects
  obtain ⟨_,eff,stable⟩ := recpt.changes
  obtain ⟨_,pending,post⟩ := eff.history
  intro j ge lt protect
  exact (write.frame j (by unfold inSpanNat;omega)).trans ((stable j (by omega)).trans
    ((post.keep j (by omega)).trans ((pending.keep j (by omega) (by omega) (by omega) (by omega)).trans
      (fr.keep j (by omega) (by omega)))))

end Program.SweepScratch
