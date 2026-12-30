import LaneCashLivePrior

namespace Program.LaneCashPageJournal
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts Request)
open LaneCashPlan (Plan destination journal)
open LaneCashPrior (origin generation shard)
open Governance (Env)
open LaneCashPriorImage (loc)
open LaneCashDestination (location)
open LaneCashIdle (inactive)
open LaneCashPageRule (Envelope)
open CollectPoolLocator (Layout Sized)
open TickPath (Site)
open TickDirectory (Resolved)
open LaneCashLivePrior (Live)
variable {s t : SvmState} {ctx ip p : Ptr} {a : Accounts} {rows : List Raw} {e : Env}
    {raw old ledger pool : Raw} {k : Key} {l : Venue.Tick.Location} {D : Layout} {plan : Plan}
    {req : Request}

theorem sizes (found : LaneCashPlan.load e a rows = some (ledger,pool)) :
    ledger.data.length = 76 ∧ pool.data.length = 88 := by
  simp [LaneCashPlan.load,guard,Option.bind_eq_some_iff,Prod.exists,RiskWire.schema] at found
  grind only

theorem unchanged (ok : LaneCashPlan.plan e a rows req = some plan)
    (sz : Sized D rows) (page : D.size k = 4393) :
    RiskWire.lookup (journal plan rows) k = RiskWire.lookup rows k := by
  by_cases zero : plan.credit = 0
  · rw [(LaneCashEffects.unpaid ok zero).2.1]
  obtain ⟨_,l,p,y,found,paid,_⟩ := LaneCashEffects.required ok (Nat.pos_of_ne_zero zero)
  obtain ⟨lenL,lenP⟩ := sizes found
  obtain ⟨left,right⟩ := LaneCashRetained.present found
  have aL := (sz _ left).trans lenL
  have aP := (sz _ right).trans lenP
  have neL : k ≠ l.account.key := by intro eq;rw [eq] at page;omega
  have neP : k ≠ p.account.key := by intro eq;rw [eq] at page;omega
  simp only [journal,paid,TickDirectory.lookup]
  cases sel : RiskWire.lookup rows k with
  | none => rfl
  | some raw =>
    have id := (RiskWire.lookup_bound sel).2
    have key : (LaneEndLedger.record l y.ledger).account.key = l.account.key := rfl
    simp only [Option.map_some,beq_iff_eq,key,id,ite_eq_right neP,ite_eq_right neL]

theorem back (ok : LaneCashPlan.plan e a rows req = some plan)
    (sz : Sized D rows) (after : Sized D (journal plan rows))
    (sel : RiskWire.lookup (journal plan rows) k = some raw) (size : raw.data.length = 4393) :
    RiskWire.lookup rows k = some raw := by
  obtain ⟨mem,name⟩ := RiskWire.lookup_bound sel
  have page := (after _ mem).trans size
  rw [name] at page
  exact (unchanged ok sz page).symm.trans sel

def start (D : Layout) (a : Accounts) (old : Raw) : Site :=
  ⟨D.ptr old.account.key,old,loc a,origin a⟩

def stop (D : Layout) (a : Accounts) (plan : Plan) (raw : Raw) : Site :=
  ⟨D.ptr raw.account.key,raw,location a plan,destination plan⟩

theorem prior (ok : LaneCashPlan.plan e a rows req = some plan)
    (live : Live D s t ctx ip a e rows k) (on : ¬inactive a) (lim : Envelope e a rows) :
    ∃ old, old.account.key = k ∧
      Resolved e a.layout (shard a) (journal plan rows) (start D a old) ∧
      TickCell.occupied old (loc a).offset ∧
      TickInspect.valid (TickCell.entry old (loc a).offset) (origin a).q ∧
      (TickCell.entry old (loc a).offset).generation = generation a ∧
      0 < (TickCell.entry old (loc a).offset).count := by
  obtain ⟨off,nz,_⟩ := LaneCashIndex.live on
  obtain ⟨_,_,_,_,page,cell,_,found,rem,_⟩ := LaneCashPrior.live live.valid off nz
  change Venue.Tick.find e a.layout (shard a) (loc a) rows = _ at found
  simp [Venue.Tick.find,live.key,Option.bind_eq_some_iff] at found
  obtain ⟨lead,entry⟩ := found
  have offset : (loc a).offset < 64 := (Venue.Tick.splitTick ..).1
  obtain ⟨header,occ,rfl⟩ := (TickCell.host live.signed offset _).mp entry
  obtain ⟨mem,name⟩ := RiskWire.lookup_bound lead
  have cap := lim page mem _ header offset
  have schema := header.1
  simp only [Governance.record,RiskWire.schema,Bool.and_eq_true,beq_iff_eq] at schema
  have size : page.data.length = 4393 := schema.1.1.1.2
  have changed := unchanged ok live.bank.sz ((live.bank.sz _ mem).trans size)
  refine ⟨page,name,⟨?_,?_,header,live.signed,offset,size⟩,occ,LaneCashPageRule.acceptable rem cap⟩
  · simp only [start,name,live.key]
  · exact changed.trans (by rw [name];exact lead)

end Program.LaneCashPageJournal
