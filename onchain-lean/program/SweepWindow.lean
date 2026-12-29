import SweepCursor

namespace Program.SweepWindow
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Portfolio
open CollectDistribution CollectCharge CollectSerialized CollectProgress CollectPair CollectMask CollectView
open CollectPrefix CollectRows CollectBudgetPass CollectBefore CollectPayEnd CollectPayPaid CashAccountsRead CashEntry
open CollectFunding CollectPoolLocator WithdrawBuffers
variable {s t u base : SvmState} {ctx a r l cur : Ptr} {e : Env} {dir : RiskWire.Directory} {c : Context}
    {st out : Cross.Stage} {keys : RiskWire.Keys} {i total prior : Nat}
    {x : Row} {xs rows : List Row} {f : Custody.State} {d : Layout} {p : Slots} {b : Book}
    {entries : List Raw} {used : List Key}

open SweepHeaders CollectPoolSweep CollectWitness

structure Window (d : Layout) (p : Slots) (b : Book) (s : SvmState)
    (st : Cross.Stage) (rows : List Row) : Prop where
  bank : Bank d s b.ctx st
  safe : SafeList d p (s.readU64 (b.ctx+152)) st.remaining
  tab : CollectTable.Table s (s.readU64 (b.ctx+152)) st.remaining
  register : Register s b.ctx b.xs st b.dir b.c rows

variable (w : Window d p b s st (x::xs))
include w

theorem view (lo : s.stackSp.toNat ≤ b.ctx.toNat) (hi : b.ctx.toNat+160 ≤ 0x400000000)
    (cap : b.xs.length ≤ 64) (dist : (b.xs.map (·.account.key)).Nodup) :
    View s b.ctx st.remaining (st.used ++ future b.dir b.c (x::xs)) := by
  have v := sameKeys w.register.mask w.register.same
  have len := congrArg List.length w.register.same
  simp only [List.length_map] at len
  exact ⟨lo,hi,w.tab,v.size,by omega,by rw [← w.register.same];exact dist,v.tracked,v.known⟩

theorem advance (start : (lp p).toNat+76 ≤ d.base)
    (low : 0x400000000 ≤ b.p.toNat) (sep : b.p.toNat+1698 ≤ (lp p).toNat)
    (margin : b.p = mp p) (room : r.toNat+80 ≤ 0x400000000)
    (gap : b.ctx.toNat+160 ≤ r.toNat) (len : st.margin.data.length = 1698)
    (lookup : b.dir b.c.domainId x.market = some keys)
    (h : CollectPair.Inputs s b.ctx b.p r (lp p) b.e b.c st keys i x total prior f)
    (op : CollectPair.source s b.ctx b.p r (lp p) i = .ok () t)
    (ok : host b.e b.c st keys x total prior = some out) :
    Window d p b t (CollectSeries.project out i (paymentAt total prior x)) xs ∧
      CollectPoolSweep.Frame d s t (mp p) (lp p) := by
  obtain ⟨bank,fr⟩ := CollectPoolSweep.step w.bank start low sep room gap len h op ok
  rw [margin] at fr
  refine ⟨⟨bank,?_,?_,CollectRegister.next w.register gap lookup h op ok⟩,fr⟩
  all_goals
    obtain ⟨change,eq,fixed⟩ := SweepCursor.update ok
    have same := SweepCursor.same low room gap h op ok
    have fresh : Bank d t b.ctx out := ⟨bank.positions,bank.sizes,bank.bytes⟩
    obtain ⟨pos,sz,im⟩ := fresh
    rw [same,eq] at pos
    rw [eq] at sz im
    have next := rewriteTable fr w.safe w.tab w.bank.sizes change fixed sz pos im
    simp only [CollectSeries.project,same,eq]
    first | exact next.1 | exact next.2

end Program.SweepWindow
