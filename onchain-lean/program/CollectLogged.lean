import CollectLogFrame

namespace Program.CollectLogged
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents EventBuffer FundBuffer CollectLog Portfolio WideMemory CollectLogSource CollectCredit CollectQuote CollectDistribution CollectCharge CollectLogFrame

/-! A real positive-debt credit from shard resolution through its
one event. No assumption about the final bytes or event call. -/
variable {s t : SvmState} {ctx slot r l p seq : Ptr} {m : Raw} {i : Nat}
    {domain account : Key} {total paid : Nat} {f : Custody.State} {x : Row}

def event (s : SvmState) (p seq : Ptr) (domain account : Key) (x : Row)
    (total paid : Nat) :=
  Cross.collectionLog domain account x (paymentAt total paid x) seq
    (value s (p+48) + (due x).toNat)
    (value s (p+64) + surplus total paid (due x).toNat)

structure Receipt (s t : SvmState) (ctx r l p seq : Ptr)
    (domain account : Key) (x : Row) (total paid : Nat) (f : Custody.State) : Prop where
  changes : ∃ v, Effect s v ctx r l p seq total paid (due x).toNat f ∧
    ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat → t.mem j = v.mem j
  trace : traceOf t = traceOf (OwnerTriple.logged s [event s p seq domain account x total paid])
  stack : t.stackSp.toNat+264 = s.stackSp.toNat

theorem logged (lookup : Collect.shard ctx slot t = .ok p s)
    (pos : Position s ctx slot r l p m i domain account)
    (h : CollectQuote.Inputs s ctx r l total paid (due x).toNat f)
    (market : x.market = RiskWire.marketAt m i) (leg : x.leg = RiskWire.readLeg m i)
    (cp : value s r = ((settled x).checkpoint % 2^128).toNat)
    (yes : CollectEffect.FitsCredit s p (due x).toNat (surplus total paid (due x).toNat) seq) :
    ∃ u, Collect.credit ctx slot r l t = .ok () u ∧
      Receipt s u ctx r l p seq domain account x total paid f := by
  obtain ⟨v,eq,eff⟩ := CollectCredit.ready lookup pos.layout h yes
  have price : ((atoms paid (due x).toNat).toNat : Int) =
      (paymentAt total paid x).atoms := by rw [CollectQuote.amount h.bounds];rfl
  have nonneg : 0 ≤ due x := Int.le_max_left _ _
  have debt : (value v (r+48) : Int) = (paymentAt total paid x).pool := by
    rw [eff.rowDebt,Int.toNat_of_nonneg nonneg];rfl
  have dust : (value v (r+64) : Int) = (paymentAt total paid x).dust := by rw [eff.rowDust];rfl
  obtain ⟨u,ok,log,stack⟩ := receipt (record pos eff) x (paymentAt total paid x) _ _ market leg
    eff.counter price ((checkpoint pos eff).trans cp) debt dust
  rw [eff.pool,eff.dust] at log
  have space := pos.record.space
  refine ⟨u,eq.trans ok,⟨v,eff,by rw [← eff.level];exact log.keep⟩,
    log.trace.trans (OwnerEmit.loggedTrace _ eff.quiet),?_⟩
  rw [stack,eff.level,u64_sub_toNat_noWrap (by exact space)]
  change s.stackSp.toNat - 264 + 264 = _
  omega

end Program.CollectLogged
