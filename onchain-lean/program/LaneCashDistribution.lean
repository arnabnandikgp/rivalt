import LaneCashPosted

namespace Program.LaneCashDistribution
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open WideMemory (value Fits Apart Stored)
open LaneCashBacking (Allocation space)
open LaneCashDebt (charge dust)
open LaneEndCredit (limit total)
variable {s t u v z : SvmState} {ctx ip l pool seq : Ptr}
    {a : Allocation} {d f : Nat}
open LaneCashJournal (Layout Reads book finish locate)

open LaneCashShift (funded)
open LaneCashPosting (room)
open LaneCashPosted (Output)

theorem criteria : space a d f ↔ funded a d f ∧ room a d f ∧ a.ledger.sequence+1 < 2^64 := by
  simp only [space,funded,room,Bool.and_eq_true,decide_eq_true_eq,and_assoc]

theorem accepted (layout : Layout ctx l pool) (h : Reads s ctx l pool a d f)
    (ok : space a d f) :
    ∃ v, book ctx l pool s = .ok (UInt64.ofNat (a.sequence+1)) v ∧
      Output s v l pool (LaneCashBacking.apply a d f) := by
  obtain ⟨enough,fit,inc⟩ := criteria.mp ok
  obtain ⟨t,first,move,ready⟩ := LaneCashShift.shift layout h enough
  obtain ⟨u,second,posted⟩ := LaneCashPosting.proceed layout ready fit
  have last := LaneCashCounters.wrote layout ready posted inc
  have get : loadU64 ctx 144 s = .ok (s.readU64 (ctx+144)) s := rfl
  exact ⟨_,by rw [book,CollectSequence.bind get,CollectSequence.bind first,
    CollectSequence.bind second,last],LaneCashPosted.result layout h move ready posted fit.2.2 inc⟩

theorem refused (layout : Layout ctx l pool) (h : Reads s ctx l pool a d f)
    (bad : ¬space a d f) :
    ∃ v code, book ctx l pool s = .err code v ∧ traceOf v = traceOf s ∧
      (code = 6013 ∨ code = 6010) := by
  by_cases enough : funded a d f
  · obtain ⟨t,first,move,ready⟩ := LaneCashShift.shift layout h enough
    have get : loadU64 ctx 144 s = .ok (s.readU64 (ctx+144)) s := rfl
    by_cases fit : room a d f
    · have full : ¬ a.ledger.sequence+1 < 2^64 := fun inc => bad (criteria.mpr ⟨enough,fit,inc⟩)
      obtain ⟨u,second,posted⟩ := LaneCashPosting.proceed layout ready fit
      have last := LaneCashCounters.over layout ready posted full
      refine ⟨u,6010,?_,posted.quiet.trans move.quiet,Or.inr rfl⟩
      rw [book,CollectSequence.bind get,CollectSequence.bind first,CollectSequence.bind second,last]
    · obtain ⟨u,second,quiet⟩ := LaneCashPosting.failed layout ready fit
      refine ⟨u,6010,?_,quiet.trans move.quiet,Or.inr rfl⟩
      rw [book,CollectSequence.bind get,CollectSequence.bind first,CollectSequence.refused second]
  · exact ⟨s,6013,LaneCashShift.refused h enough,rfl,Or.inl rfl⟩

theorem decision (layout : Layout ctx l pool) (h : Reads u ctx l pool a d f)
    (nonzero : value s (ctx+208) ≠ 0)
    (ledger : LaneCashPool.ledger ctx s = .ok l t)
    (shard : Collect.shard ctx (ip+53) t = .ok pool u) :
    (space a d f ∧ ∃ v, LaneCashPool.post ctx ip s = .ok (UInt64.ofNat (a.sequence+1)) v ∧
      Output u v l pool (LaneCashBacking.apply a d f)) ∨
    (¬space a d f ∧ ∃ v code, LaneCashPool.post ctx ip s = .err code v ∧ traceOf v = traceOf u ∧
      (code = 6013 ∨ code = 6010)) := by
  have eq : LaneCashPool.post ctx ip s = book ctx l pool u := by
    rw [LaneCashJournal.positive nonzero,locate,CollectSequence.bind ledger,CollectSequence.bind shard]
  simp only [eq]
  by_cases ok : space a d f
  · exact Or.inl ⟨ok,accepted layout h ok⟩
  · exact Or.inr ⟨ok,refused layout h ok⟩

end Program.LaneCashDistribution
