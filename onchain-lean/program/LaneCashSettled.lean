import LaneCashMigration

namespace Program.LaneCashSettled
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts Request)
open LaneCashPlan (Plan)
open LaneCashHost (early)
open CollectPoolLocator (Layout Sized Data)
open LaneCashBank (outside)
open LaneCashOutcome (record position)
open LaneCashPageNames (data)
open OwnerTriple (logged)
open LaneCashMigrated (Migrated clear)
open LaneCashProvision (Original)
open LaneCashReady (Ready)
open LaneCashProvisional (root)
variable {s t u : SvmState} {ctx ip r m keyPtr j : Ptr} {a : Accounts} {rows : List Raw} {k : Key}
    {D : Layout} {plan : Plan} {req : Request} {out : Venue.Tick.Change} {older : List Key}

def free (D : Layout) (ctx m ip r : Ptr) (plan : Plan) (out : Venue.Tick.Change) (j : Ptr) :=
  (j.toNat < ctx.toNat+32 ∨ ctx.toNat+472 ≤ j.toNat) ∧
  (j.toNat < m.toNat ∨ m.toNat+1698 ≤ j.toNat) ∧
  (j.toNat < ip.toNat ∨ ip.toNat+157 ≤ j.toNat) ∧ ¬ inSpanNat r 124 j ∧
  outside D plan j ∧ clear D out j

structure Settled (D : Layout) (s u : SvmState) (ctx m ip r : Ptr) (a : Accounts)
    (rows : List Raw) (plan : Plan) (out : Venue.Tick.Change) : Prop where
  recordData : BytesAt u r (record a out.location).data
  margin : BytesAt u m (root a plan).data
  positionData : BytesAt u ip (position a plan).data
  names : out.pages.map (·.account.key) = rows.map (·.account.key)
  pages : ∀ k ∈ out.used, D.size k = 4393
  sizes : Sized D out.pages
  data : Data D u out.pages
  trace : traceOf u = traceOf (logged s (early a plan out.location))
  align : u.stackSp.toNat % 8 = s.stackSp.toNat % 8
  level : u.stackSp.toNat ≤ s.stackSp.toNat ∧ s.stackSp.toNat ≤ u.stackSp.toNat+1728
  keep : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat → free D ctx m ip r plan out j → u.mem j = s.mem j

theorem append (s : SvmState) (xs ys : List Bytes) :
    logged (logged s xs) ys = logged s (xs ++ ys) := by
  simp only [logged,List.map_append,List.append_assoc]

theorem clearBefore (move : Migrated D t u ctx r a rows plan out)
    (low : j.toNat < D.base) : clear D out j := by
  intro k mem
  have size := move.pages k mem
  have above := D.low k (by omega)
  unfold inSpanNat
  omega

theorem combine (orig : Original D s ctx m ip r keyPtr a)
    (step : Ready D s t ctx m ip a rows plan older req.into)
    (move : Migrated D t u ctx r a rows plan out) :
    Settled D s u ctx m ip r a rows plan out := by
  have dep := step.level
  have used := LaneCashMemberStart.budget a plan req.into
  have after := move.level
  have sp := orig.below
  obtain ⟨hi,low,mid,key,last,endAt⟩ := orig.bounds
  have keep (j : Ptr) (ge : m.toNat ≤ j.toNat) (lt : j.toNat < r.toNat) :
      u.mem j = t.mem j :=
    move.keep j (by omega) (by omega) (by unfold inSpanNat;omega) (clearBefore move (by omega))
  refine ⟨move.recordData,?_,?_,move.names,move.pages,move.sizes,move.data,?_,?_,⟨by omega,by omega⟩,?_⟩
  · apply FundEvent.move step.margin
    intro j ge lt
    rw [LaneCashProvisional.ms orig.shape] at lt
    exact keep j ge (by omega)
  · apply FundEvent.move step.position
    intro j ge lt
    rw [LaneCashCopy.size orig.shape] at lt
    exact keep j (by omega) (by omega)
  · rw [move.trace,LaneCashAfter.trace _ step.trace,append]
    rfl
  · rw [move.align,← dep,Nat.add_mod]
    have aligned : LaneCashReady.cost a plan req.into % 8 = 0 := by
      unfold LaneCashReady.cost LaneCashNotify.cost LaneCashBank.spent
      split
      · decide
      · split <;> split <;> decide
    rw [aligned,Nat.add_zero,Nat.mod_mod]
  · intro j ge free
    obtain ⟨off,ma,pos,rec,away,unused⟩ := free
    exact (move.keep j (by omega) off rec unused).trans
      (step.keep j ge (by omega) (by omega) (by omega) (by omega) (by omega) ma pos away)

end Program.LaneCashSettled
