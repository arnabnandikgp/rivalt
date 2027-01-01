import LaneCashLiveDirectory

namespace Program.LaneCashLiveMask
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts)
open LaneCashPlan (Plan destination journal witnesses)
open LaneCashPrior (origin)
open Governance (Env)
open LaneCashDestination (licensed)
open LaneCashHost (placement)
open LaneCashIdle (inactive)
open CollectPoolLocator (Layout)
open TickPath (Site Pages)
open LaneCashPageJournal (start stop)
open TickAgreement (Context)
variable {a : Accounts} {rows : List Raw} {e : Env} {raw old : Raw} {k dest : Key} {D : Layout}
    {plan : Plan} {c d : Venue.Tick.Cell} {out : Venue.Tick.Change} {cap : Ptr} {src dst : Site}
    {lrec exec : Raw} {used : List Key}

theorem keys (pages : Pages src dst) (c d : Venue.Tick.Cell) (rows : List Raw)
    (used : List Key) (k : Key) :
    k ∈ (TickRule.change src dst rows c d).used ++ used ↔
      k ∈ dst.raw.account.key :: (used ++ [src.raw.account.key]) := by
  by_cases eq : src.loc = dst.loc
  · have same := pages.same (pages.staying.mp eq).1
    simp only [TickRule.change,ite_eq_left eq,List.mem_append,List.mem_cons,List.not_mem_nil,
      or_false,same]
    grind only
  · simp only [TickRule.change,ite_eq_right eq,List.mem_append,List.mem_cons,List.not_mem_nil,
      or_false]
    grind only

theorem mask (h : Context e lrec exec rows src dst cap) (pages : Pages src dst)
    (move : Venue.Tick.migrate e lrec exec rows src.x dst.x false = some out)
    (original : List Raw) (used : List Key) :
    Cross.accountSet original (out.used ++ used) =
      Cross.accountSet original (dst.raw.account.key :: (used ++ [src.raw.account.key])) := by
  obtain ⟨c,d,_,rfl⟩ := (TickAgreement.host h pages).mp move
  apply Bool.eq_iff_iff.mpr
  rw [Cross.exactSet,Cross.exactSet]
  simp only [keys pages c d rows used]

def visited (plan : Plan) (k dest : Key) := dest :: (witnesses plan ++ [k])

theorem spec (go : licensed a = true) (on : ¬inactive a)
    (h : Context e a.layout a.execution (journal plan rows)
      (start D a old) (stop D a plan raw) cap)
    (pages : Pages (start D a old) (stop D a plan raw)) :
    placement e a rows plan = some out ↔
      Venue.Tick.migrate e a.layout a.execution (journal plan rows)
        (origin a) (destination plan) false = some out ∧
      Cross.accountSet rows (visited plan old.account.key raw.account.key) = true := by
  unfold licensed at go
  rw [placement,go,(LaneCashIndex.live on).1]
  simp [guard,Option.bind_eq_some_iff]
  exact fun move => mask h pages move rows (witnesses plan)

end Program.LaneCashLiveMask
