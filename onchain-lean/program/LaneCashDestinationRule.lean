import LaneCashPageJournal

namespace Program.LaneCashDestinationRule
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts Request)
open LaneCashPlan (Plan journal)
open LaneCashPrior (shard)
open Governance (Env)
open LaneCashPriorImage (loc)
open LaneCashDestination (location)
open LaneCashHost (placement)
open LaneCashIdle (inactive)
open CollectPoolLocator (Layout)
open TickDirectory (Resolved)
open LaneCashPageJournal (start stop)
variable {t : SvmState} {r : Ptr} {a : Accounts} {rows : List Raw} {e : Env} {raw old : Raw}
    {k dest : Key} {D : Layout} {plan : Plan} {req : Request} {c d : Venue.Tick.Cell}
    {out : Venue.Tick.Change} {env : FirmRule.Env} {cap : Ptr}

def Present (e : Env) (a : Accounts) (plan : Plan) (rows : List Raw) (k : Key) :=
  ∃ raw, RiskWire.lookup (journal plan rows) k = some raw ∧
    TickHeader.accepts e raw a.layout (shard a) (location a plan)

theorem indexed (dir : LaneCashWire.directory env a) (prior : LaneCashPrior.valid e a rows)
    (on : ¬inactive a) (ok : LaneCashPlan.plan e a rows req = some plan)
    (rec : BytesAt t r a.execution.data) (size : a.execution.data.length = 124)
    (limit : read a.layout.data 56 8 = cap.toNat) (D : Layout) (old raw : Raw) :
    TickRule.Indexed a.layout a.execution (start D a old) (stop D a plan raw) cap := by
  obtain ⟨off,nz,_⟩ := LaneCashIndex.live on
  obtain ⟨lo,hi,pos,code,_⟩ := LaneCashPrior.live prior off nz
  have tag := (LaneCashLocation.encoded rec size pos code).1
  simp only [LaneCashWire.directory,Bool.and_eq_true,beq_iff_eq] at dir
  exact ⟨⟨(LaneCashEffects.invariant ok).2.2.1.symm,dir.1.2,
      dir.1.1.2.trans dir.1.1.1.1.1.1.1.1.2.symm,
      dir.2.trans dir.1.1.1.1.1.1.1.2.symm,(LaneCashPrior.funded prior).2.2.2,by rw [tag];rfl⟩,
    nz,⟨lo,hi⟩,rfl,rfl,pos,code,limit⟩

theorem cached (prev : Resolved e a.layout (shard a) (journal plan rows) (start D a old))
    (valid : TickLocate.valid (location a plan))
    (key : Venue.Tick.pageKey e a.layout (shard a) (location a plan) = some dest)
    (next : Venue.Tick.find e a.layout (shard a) (location a plan)
      (Venue.Tick.replace (journal plan rows) (Venue.Tick.writeCell old (loc a) c)) = some (raw,d)) :
    Present e a plan rows dest := by
  simp [Venue.Tick.find,key,Option.bind_eq_some_iff] at next
  obtain ⟨sel,body⟩ := next
  have hdr := ((TickCell.host valid (Venue.Tick.splitTick ..).1 _).mp body).1
  rw [TickDirectory.lookup] at sel
  obtain ⟨item,hit,eq⟩ := Option.map_eq_some_iff.mp sel
  refine ⟨item,hit,?_⟩
  simp only [Venue.Tick.pageIdentity,beq_iff_eq] at eq
  split at eq
  · rename_i same
    have prior : RiskWire.lookup (journal plan rows) old.account.key = some old := prev.lookup
    have name := (RiskWire.lookup_bound hit).2
    rw [← name,same,prior] at hit
    cases hit
    subst raw
    exact (TickDirectory.sameHeader prev.size prev.off c).mp hdr
  · rw [eq];exact hdr

theorem required (prev : Resolved e a.layout (shard a) (journal plan rows) (start D a old))
    (occ : TickCell.occupied old (loc a).offset)
    (record : TickRule.Indexed a.layout a.execution (start D a old) (stop D a plan raw) cap)
    (valid : TickLocate.valid (location a plan))
    (key : Venue.Tick.pageKey e a.layout (shard a) (location a plan) = some dest)
    (on : ¬inactive a) (put : placement e a rows plan = some out) :
    Present e a plan rows dest := by
  simp [placement,guard,Option.bind_eq_some_iff,(LaneCashIndex.live on).1] at put
  obtain ⟨_,move,_⟩ := put
  change Venue.Tick.migrate e a.layout a.execution (journal plan rows)
    (start D a old).x (stop D a plan raw).x false = some out at move
  rw [TickRule.rule record prev occ,Option.bind_eq_bind,Option.bind_eq_some_iff] at move
  obtain ⟨c,_,step⟩ := move
  by_cases same : loc a = location a plan
  · have prevKey : Venue.Tick.pageKey e a.layout (shard a) (loc a) = some old.account.key := prev.key
    rw [same,key] at prevKey
    have header : TickHeader.accepts e old a.layout (shard a) (loc a) := prev.header
    rw [same] at header
    exact ⟨old,by rw [Option.some.inj prevKey];exact prev.lookup,header⟩
  · simp [TickRule.step,start,stop,same,guard,Option.bind_eq_some_iff,Prod.exists] at step
    obtain ⟨_,_,_,found,_⟩ := step
    exact cached prev valid key found

end Program.LaneCashDestinationRule
