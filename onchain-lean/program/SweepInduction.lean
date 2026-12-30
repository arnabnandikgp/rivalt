import SweepForward

namespace Program.SweepInduction
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Portfolio
open CollectDistribution CollectCharge CollectSerialized CollectProgress CollectPair CollectMask CollectView
open CollectPrefix CollectRows CollectBudgetPass CollectBefore CollectPayEnd CollectPayPaid CashAccountsRead CashEntry
open CollectFunding CollectPoolLocator WithdrawBuffers
variable {s t u base : SvmState} {ctx a r l cur : Ptr} {e : Env} {dir : RiskWire.Directory} {c : Context}
    {st out : Cross.Stage} {keys : RiskWire.Keys} {i total prior : Nat}
    {x : Row} {xs rows : List Row} {f : Custody.State} {d : Layout} {p : Slots} {b : Book}
    {entries : List Raw} {used : List Key}

open SweepWindow CollectAllocate CollectDebit WideMemory CollectTable
open SweepState

/- The only service required at payment time is the settlement
address result for a reached, positive debt. No credit is assumed. -/
inductive Reached (base : SvmState) (b : Book) (p : Slots) : Nat → SvmState → Prop
  | start : Reached base b p 0 base
  | more {i : Nat} {s t : SvmState} :
    Reached base b p i s →
    CollectPair.source s b.ctx b.p (cell b i) (lp p) i = .ok () t → Reached base b p (i+1) t

def Service (base : SvmState) (b : Book) (p : Slots) (rows : List Row) :=
  ∀ i x, rows[i]? = some x → 0 < due x → ∀ t, Reached base b p i t →
    CollectShard.Derived t b.ctx (slot b.p i) (b.keys i).settlement

theorem step (cfg : Fixed d p b f total)
    (live : Live d p b f total s st i prior xs)
    (reach : Reached base b p i s) (svc : Service base b p rows)
    (suffix : ∀ j y, xs[j]? = some y → rows[i+j]? = some y) :
    CollectSweep.Ready b.ctx b.p (lp p) b.e b.dir b.c f total s st (cell b i) i prior xs := by
  induction xs generalizing s st i prior with
  | nil => trivial
  | cons x xs ih =>
    have hit := suffix 0 x rfl
    rw [Nat.add_zero] at hit
    have h := SweepRow.inputs cfg live (fun pos => svc i x hit pos s reach)
    refine ⟨_,(SweepRow.link cfg live).1,h,?_⟩
    intro t out op ok
    have next : cell b i + 80 = cell b (i+1) := by
      rw [cell,cell,show 160+80*(i+1) = 160+80*i+80 by omega,UInt64.add_assoc]
      simp only [UInt64.ofNat_add,show UInt64.ofNat 80 = 80 by rfl]
    rw [next]
    apply ih (SweepForward.advance cfg live h op ok) (.more reach op)
    intro j y atRow
    rw [show i+1+j=i+(j+1) by omega]
    exact suffix (j+1) _ atRow

theorem beginSweep (cfg : Fixed d p b f total)
    (live : Live d p b f total base (start b) 0 0 rows) (svc : Service base b p rows) :
    CollectSweep.Ready b.ctx b.p (lp p) b.e b.dir b.c f total base (start b)
      (b.ctx+160) 0 0 rows :=
  step cfg live .start svc (fun j _ hit => by rw [Nat.zero_add];exact hit)

end Program.SweepInduction
