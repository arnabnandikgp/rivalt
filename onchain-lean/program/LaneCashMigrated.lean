import LaneCashPageImages

namespace Program.LaneCashMigrated
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts)
open LaneCashPlan (Plan journal witnesses)
open Governance (Env)
open LaneCashHost (placement)
open LaneCashIdle (result)
open CollectPoolLocator (Layout Sized Data)
open LaneCashLiveMigration (Complete)
open LaneCashPageJournal (start stop)
open LaneCashLanding (Landed)
open LaneCashBank (Bank)
open LaneCashOutcome (record)
open LaneCashEvents (membership first)
open LaneCashPageNames (data)
open LaneCashAttach (Bounds)
open LaneCashPageFrame (Apart unchanged)
open OwnerTriple (logged)
variable {s t u v y : SvmState} {ctx ip r layout m keyPtr cap j : Ptr} {a : Accounts}
    {rows : List Raw} {e : Env} {raw old : Raw} {k dest : Key} {x : Venue.Tick.Member} {D : Layout}
    {plan : Plan} {c d : Venue.Tick.Cell} {out : Venue.Tick.Change}

def clear (D : Layout) (out : Venue.Tick.Change) (j : Ptr) :=
  ∀ k ∈ out.used, ¬ inSpanNat (D.ptr k) 4393 j

structure Migrated (D : Layout) (s t : SvmState) (ctx r : Ptr) (a : Accounts)
    (rows : List Raw) (plan : Plan) (out : Venue.Tick.Change) : Prop where
  recordData : BytesAt t r (record a out.location).data
  names : out.pages.map (·.account.key) = rows.map (·.account.key)
  pages : ∀ k ∈ out.used, D.size k = 4393
  sizes : Sized D out.pages
  data : Data D t out.pages
  trace : traceOf t = traceOf (logged s [membership a plan out.location])
  align : t.stackSp.toNat % 8 = s.stackSp.toNat % 8
  level : t.stackSp.toNat ≤ s.stackSp.toNat ∧ s.stackSp.toNat ≤ t.stackSp.toNat+928
  keep : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat →
    (j.toNat < ctx.toNat+32 ∨ ctx.toNat+472 ≤ j.toNat) →
    ¬ inSpanNat r 124 j → clear D out j → t.mem j = s.mem j

theorem visitedBoth (land : Landed D s t ctx r cap e a rows plan k dest old raw)
    (ok : placement e a rows plan = some out) :
    old.account.key ∈ out.used ∧ raw.account.key ∈ out.used := by
  obtain ⟨c,d,_,rfl⟩ := (TickAgreement.host land.context land.pages).mp ((land.model out).mp ok)
  unfold TickRule.change
  split
  · rename_i same
    have eq : old = raw := land.pages.same (land.pages.staying.mp same).1
    simp [start,eq]
  · simp [start,stop]

theorem pages (land : Landed D s t ctx r cap e a rows plan k dest old raw)
    (ok : placement e a rows plan = some out) :
    ∀ key ∈ out.used, D.size key = 4393 := by
  obtain ⟨c,d,_,rfl⟩ := (TickAgreement.host land.context land.pages).mp ((land.model out).mp ok)
  have x : D.size old.account.key = 4393 := (data land _ land.context.old).1
  have y : D.size raw.account.key = 4393 := (data land _ land.context.dest).1
  unfold TickRule.change
  split <;> simp [start,stop] <;> grind only

theorem active (proof : Complete D s t ctx r layout e a rows plan k out)
    (ok : placement e a rows plan = some out)
    (bounds : Bounds D ctx m ip r keyPtr) (sep : Apart D) :
    Migrated D s t ctx r a rows plan out := by
  obtain ⟨u,v,old,raw,dest,fr,land,done⟩ := proof
  have first := fr.level
  have second := land.frame.level
  obtain ⟨_,_,post⟩ := done.receipt
  have cost := post.level
  have hi := bounds.low
  have pos : (ctx+328).toNat = ctx.toNat+328 := u64_add_ofNat_toNat_noWrap (k:=328) (by omega)
  have gen : (ctx+328+19).toNat = (ctx+328).toNat+19 :=
    u64_add_ofNat_toNat_noWrap (k:=19) (by omega)
  obtain ⟨sizes,data⟩ := LaneCashPageImages.result land done bounds sep ok
  have trace := land.frame.trace.trans fr.quiet
  refine ⟨done.updated,(LaneCashPageNames.migrated land ok).trans (LaneCashView.names _ _),
    pages land ok,sizes,data,done.trace.trans (LaneCashAfter.trace _ trace),by omega,⟨by omega,by omega⟩,?_⟩
  intro j ge off away free
  obtain ⟨one,two⟩ := visitedBoth land ok
  exact (unchanged land done (by omega) ⟨free _ one,free _ two⟩
    ⟨by unfold inSpanNat;omega,away⟩).trans ((land.frame.keep j (by omega) (by omega) (by omega)).trans
      (fr.keep j ge (by omega)))

theorem idle (bank : Bank D s ctx (journal plan rows) (witnesses plan))
    (fr : TickMemberFrame.Frame s u (ctx+328) 0) (done : LaneCashIdleEvent.Done u t r a plan)
    (bounds : Bounds D ctx m ip r keyPtr) :
    Migrated D s t ctx r a rows plan (result a plan rows) := by
  have first := fr.level
  have cost := done.level
  obtain ⟨hi,low,mid,key,last,endAt⟩ := bounds
  have pos : (ctx+328).toNat = ctx.toNat+328 := u64_add_ofNat_toNat_noWrap (k:=328) (by omega)
  have retained (j : Ptr) (ge : s.stackSp.toNat ≤ j.toNat)
      (off : j.toNat < ctx.toNat+32 ∨ ctx.toNat+472 ≤ j.toNat)
      (away : ¬ inSpanNat r 124 j) : t.mem j = s.mem j :=
    (done.keep j (by omega) away).trans (fr.keep j ge (by omega))
  refine ⟨done.updated,LaneCashView.names _ _,by simp [result],bank.sz,?_,
    done.trace.trans (LaneCashAfter.trace _ fr.quiet),by omega,⟨by omega,by omega⟩,
    fun j ge off away _ => retained j ge off away⟩
  have lo := bank.view.lo
  intro x mem
  have size := bank.sz x mem
  apply FundEvent.move (CollectPoolLocator.original (d:=D) bank.view.tab bank.atPtr x mem)
  intro j ge lt
  have above := D.low x.account.key (by omega)
  exact retained j (by omega) (by omega) (by unfold inSpanNat;omega)

end Program.LaneCashMigrated
