import CollectWitness

namespace Program.CollectRegister
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Portfolio
open CollectDistribution CollectCharge CollectSerialized CollectProgress CollectPair CollectMask CollectView CollectBits CollectWitness

variable {s t : SvmState} {ctx a r l : Ptr} {e : Env} {dir : RiskWire.Directory} {c : Context}
    {st out : Cross.Stage} {keys : RiskWire.Keys} {i total prior : Nat}
    {x : Row} {xs : List Row} {f : Custody.State} {entries : List Raw}

theorem next (before : Register s ctx entries st dir c (x :: xs))
    (gap : ctx.toNat+160 ≤ r.toNat) (lookup : dir c.domainId x.market = some keys)
    (h : CollectPair.Inputs s ctx a r l e c st keys i x total prior f)
    (op : CollectPair.source s ctx a r l i = .ok () t)
    (ok : host e c st keys x total prior = some out) :
    Register t ctx entries (CollectSeries.project out i (paymentAt total prior x)) dir c xs := by
  have initial := before.mask
  rw [future,lookup] at initial
  rcases h with flat | ⟨used,row⟩
  · have same := CollectBits.free flat gap op
    rw [host,CollectShardHost.free (CollectDistribution.empty total prior x flat.empty).1] at ok
    cases ok
    refine ⟨before.same,sameList (sameBits initial same) ?_⟩
    intro k
    simp only [CollectSeries.project,List.mem_append,List.mem_cons]
    grind
  have pos : 0 < (paymentAt total prior x).pool := by
    have := row.before.quote.pos
    change 0 < due x
    omega
  obtain ⟨pool,seq,sel,valid,fit,eq⟩ := (CollectShardHost.paid pos out).mp ok
  obtain ⟨acc,u,w,run,im,marked,fr,found,applied⟩ := CollectRowReceipt.posted row sel valid fit
  unfold CollectPair.source at op
  rw [op] at run
  cases run
  have layout := (CollectCarry.position row.before fr im (row.size _ sel) valid
    (CollectRowReceipt.incoming row sel found)).layout
  have lo := row.before.below
  have depth := fr.level
  have same := CollectBits.paid applied gap row.before.margin.low (by omega) layout
  have now := sameKeys (sameBits (seen marked) same) before.same.symm
  have old := sameKeys (seen row.view) before.same.symm
  subst out
  refine ⟨before.same.trans (CollectBits.replaced _ _ _).symm,sameList now ?_⟩
  intro k
  have priorKeys := (names old k).trans (names initial k).symm
  simp only [CollectSeries.project,CollectShardHost.stage,List.mem_append,List.mem_cons] at priorKeys ⊢
  grind

theorem all (before : Register s ctx entries st dir c xs)
    (gap : ctx.toNat+160 ≤ r.toNat) (room : r.toNat+80*xs.length < 2^64)
    (h : CollectSweep.Ready ctx a l e dir c f total s st r i prior xs)
    (op : CollectSweep.applyAll s ctx a r l i xs.length = .ok () t)
    (ok : CollectSeries.run e dir c st i total prior xs = some out) :
    Seen t ctx entries out.used ∧ entries.map (·.account.key) = out.remaining.map (·.account.key) := by
  induction xs generalizing s st r i prior with
  | nil =>
    rw [CollectSeries.empty] at ok
    change SvmStep.ok () s = _ at op
    cases ok
    cases op
    exact ⟨by simpa only [future,List.append_nil] using before.mask,before.same⟩
  | cons x xs ih =>
    obtain ⟨keys,lookup,input,more⟩ := h
    rw [List.length_cons,CollectSweep.next] at op
    rw [CollectSeries.next lookup,Option.bind_eq_some_iff] at ok
    obtain ⟨u,first,last⟩ := op
    obtain ⟨mid,credit,rest⟩ := ok
    have after := next before gap lookup input first credit
    rw [List.length_cons] at room
    have pos : (r+80).toNat = r.toNat+80 := u64_add_ofNat_toNat_noWrap (k := 80) (by omega)
    exact ih after (by omega) (by omega) (more _ _ first credit) last rest

theorem finish (before : Register s ctx entries st dir c xs)
    (gap : ctx.toNat+160 ≤ r.toNat) (room : r.toNat+80*xs.length < 2^64)
    (cap : entries.length ≤ 64) (unique : (entries.map (·.account.key)).Nodup)
    (h : CollectSweep.Ready ctx a l e dir c f total s st r i prior xs)
    (op : CollectSweep.applyAll s ctx a r l i xs.length = .ok () t)
    (ok : CollectSeries.run e dir c st i total prior xs = some out) (u : SvmState) :
    Collect.finish ctx t = .ok () u ↔ Cross.accountSet entries out.used = true ∧ u = t := by
  have witness := (all before gap room h op ok).1
  exact CollectMask.complete witness.size cap unique witness.known witness.tracked u

end Program.CollectRegister
