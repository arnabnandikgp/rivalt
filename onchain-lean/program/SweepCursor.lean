import SweepHeaders

namespace Program.SweepCursor
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Portfolio
open CollectDistribution CollectCharge CollectSerialized CollectProgress CollectPair CollectMask CollectView
open CollectPrefix CollectRows CollectBudgetPass CollectBefore CollectPayEnd CollectPayPaid CashAccountsRead CashEntry
open CollectFunding CollectPoolLocator WithdrawBuffers
variable {s t u base : SvmState} {ctx a r l cur : Ptr} {e : Env} {dir : RiskWire.Directory} {c : Context}
    {st out : Cross.Stage} {keys : RiskWire.Keys} {i total prior : Nat}
    {x : Row} {xs rows : List Row} {f : Custody.State} {d : Layout} {p : Slots} {b : Book}
    {entries : List Raw} {used : List Key}

open SweepHeaders CollectPoolSweep

theorem update (ok : host e c st keys x total prior = some out) :
    ∃ change : Raw → Raw, out.remaining = st.remaining.map change ∧
      ∀ a, (change a).account = a.account ∧ (change a).executable = a.executable := by
  unfold host at ok
  by_cases flat : due x = 0
  · rw [CollectShardHost.free (CollectDistribution.empty total prior x flat).1] at ok
    cases ok
    exact ⟨id,(List.map_id ..).symm,fun _ => ⟨rfl,rfl⟩⟩
  have nn : 0 ≤ due x := Int.le_max_left _ _
  have pos : 0 < (paymentAt total prior x).pool := by change 0 < due x;omega
  obtain ⟨pool,seq,_,_,_,eq⟩ := (CollectShardHost.paid pos out).mp ok
  subst out
  refine ⟨replace keys.settlement (CollectShardHost.updated pool (paymentAt total prior x) seq),rfl,?_⟩
  intro a
  unfold replace
  split <;> exact ⟨rfl,rfl⟩

theorem same (low : 0x400000000 ≤ a.toNat)
    (room : r.toNat+80 ≤ 0x400000000) (gap : ctx.toNat+160 ≤ r.toNat)
    (h : CollectPair.Inputs s ctx a r l e c st keys i x total prior f)
    (op : CollectPair.source s ctx a r l i = .ok () t)
    (ok : host e c st keys x total prior = some out) :
    t.readU64 (ctx+152) = s.readU64 (ctx+152) := by
  rcases h with flat | ⟨used,row⟩
  · obtain ⟨v,run,write,_⟩ := CollectPair.free flat ctx l
    rw [op] at run
    cases run
    have off : (ctx+152).toNat = ctx.toNat+152 := u64_add_ofNat_toNat_noWrap (k := 152) (by omega)
    exact MemBytes.readU64_of_mem_eq (by omega) (fun j _ lt => write.frame j (by unfold inSpanNat;omega))
  have pos : 0 < (paymentAt total prior x).pool := by
    have := row.before.quote.pos
    change 0 < due x
    omega
  obtain ⟨pool,seq,sel,valid,fit,_⟩ := (CollectShardHost.paid pos out).mp ok
  obtain ⟨acc,v,y,run,im,_,fr,found,applied⟩ := CollectRowReceipt.posted row sel valid fit
  unfold CollectPair.source at op
  rw [op] at run
  cases run
  exact cursor fr applied row.before.below gap row.before.margin.low
    (CollectCarry.position row.before fr im (row.size _ sel) valid
      (CollectRowReceipt.incoming row sel found)).layout

end Program.SweepCursor
