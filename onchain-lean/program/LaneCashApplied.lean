import LaneCashPayRun

namespace Program.LaneCashApplied
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashBank (Bank spent outside)
open LaneCashPlan (out journal witnesses snapshot)
open LaneCashWire (Accounts money policy terms)
open LaneCashProvisional (root ms ps Shape)
open LaneCashAttach (Before)
open LaneCashProvision (Original)
open LaneCashEvents (first)
open CollectPoolLocator (Layout)
open Portfolio (Row)
open Governance (Env)
open LaneCashAfter (After)
open LaneCashMove (release)
open LaneCashDebit (debit)
open LaneCashReleased (Output)
variable {s t u v : SvmState} {ctx m ip r keyPtr n : Ptr} {D : Layout} {ac : Accounts} {x : Row}
    {y : LaneCashMove.Funds} {rows : List Raw} {used older : List Key}
    {pair : Option LaneCashPlan.AccountsPaid} {e : Env} {plan : LaneCashPlan.Plan}

structure Applied (D : Layout) (s t : SvmState) (ctx m ip : Ptr) (ac : Accounts)
    (rows : List Raw) (plan : LaneCashPlan.Plan) (older : List Key) : Prop where
  bank : Bank D t ctx (journal plan rows) (witnesses plan ++ older)
  margin : BytesAt t m (root ac plan).data
  position : BytesAt t ip (LaneCashOutcome.position ac plan).data
  level : t.stackSp.toNat + LaneCashNotify.cost ac plan + spent plan + 112 = s.stackSp.toNat
  trace : traceOf t = traceOf (OwnerTriple.logged s (first ac plan))
  keep : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat →
    (j.toNat < ctx.toNat+32 ∨ ctx.toNat+40 ≤ j.toNat) →
    (j.toNat < ctx.toNat+80 ∨ ctx.toNat+128 ≤ j.toNat) →
    (j.toNat < ctx.toNat+144 ∨ ctx.toNat+152 ≤ j.toNat) →
    (j.toNat < ctx.toNat+160 ∨ ctx.toNat+240 ≤ j.toNat) →
    (j.toNat < ctx.toNat+432 ∨ ctx.toNat+472 ≤ j.toNat) →
    (j.toNat < m.toNat ∨ m.toNat+1698 ≤ j.toNat) →
    (j.toNat < ip.toNat ∨ ip.toNat+157 ≤ j.toNat) →
    outside D plan j → t.mem j = s.mem j

theorem join (original : Original D s ctx m ip r keyPtr ac)
    (outcome : Output s t ctx x (money ac))
    (write : LaneCashDebit.Effect t u m ip ac (out ac x y none used))
    (after : After D u v ctx m ip ac rows (out ac x y pair used) older) :
    Applied D s v ctx m ip ac rows (out ac x y pair used) older := by
  have first := outcome.level
  have next := write.level
  have quiet := write.accounts.quiet.trans outcome.quiet
  refine ⟨after.bank,after.margin,after.position,by rw [after.level,next,first],
    after.trace.trans (LaneCashAfter.trace _ quiet),?_⟩
  intro j above mask accum charge data rates ma position journal
  have debit := write.accounts.frame j (by rw [ms original.shape];unfold inSpanNat;omega)
    (by rw [ps original.shape];unfold inSpanNat;omega)
  exact (after.keep j (by rw [next];omega) mask position journal).trans
    (debit.trans (outcome.keep j above accum charge data rates))

theorem limits (shape : Shape ac) (snap : snapshot e ac rows = some (x,used))
    (ok : release (money ac) n.toNat x (policy ac) = some y) :
    LaneCashClaimTerms.Terms ac (out ac x y none used) := by
  obtain ⟨_,_,_,_,_,free,healthy,eq⟩ := LaneCashMove.outgoing.mp ok
  have funded := ((LaneCashHealth.eligibility _ _ _ _).mp healthy).1
  obtain ⟨cash,frac,_⟩ := (LaneCashHealth.funded_iff ..).mp funded
  have bound : y.free ≤ LaneEndCredit.limit := by rw [eq];exact free
  unfold LaneEndCredit.limit at cash bound
  unfold LaneEndCredit.unit at frac
  have leg := (LaneCashSelection.quote snap).2.1
  have basis : (Portfolio.settled x).basis = (Venue.Release.leg ac.position).basis :=
    (Portfolio.settlement x).2.1.trans (congrArg Rivalt.Risk.Leg.basis leg)
  exact ⟨shape,basis,show y.cash < 2^64 by omega,show y.free < 2^64 by omega,
    show y.fraction < 2^64 by omega⟩

theorem prepared (original : Original D s ctx m ip r keyPtr ac)
    (outcome : Output s t ctx x (money ac))
    (snap : snapshot e ac rows = some (x,used))
    (ok : release (money ac) n.toNat x (policy ac) = some y) :
    ∃ u, debit ctx m ip (UInt64.ofNat y.cash) (UInt64.ofNat y.free) t = .ok () u ∧
      LaneCashDebit.Effect t u m ip ac (out ac x y none used) ∧
      Before D u ctx m ip r keyPtr ac x y used := by
  have terms := limits original.shape snap ok
  have eq := (LaneCashMove.outgoing.mp ok).2.2.2.2.2.2.2
  have frac : (t.readU64 (ctx+464)).toNat = y.fraction := by rw [eq];exact outcome.left
  obtain ⟨u,op,write⟩ := LaneCashDebit.run (LaneCashProvision.debitInput original outcome) terms frac
  exact ⟨u,op,write,LaneCashProvision.before original outcome write⟩

end Program.LaneCashApplied
