import LaneCashLiveMigration
import BankReleasePreserved

namespace Program.LaneCashPageNames
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts)
open LaneCashPlan (Plan journal)
open LaneCashPrior (shard)
open Governance (Env)
open LaneCashHost (placement)
open CollectPoolLocator (Layout)
open TickPath (Site source final middle)
open TickDirectory (Resolved)
open LaneCashLanding (Landed)
variable {s t y : SvmState} {ctx r b cap j : Ptr} {a : Accounts} {rows : List Raw} {e : Env}
    {raw old item : Raw} {k dest : Key} {x : Venue.Tick.Member} {D : Layout} {plan : Plan}
    {c d : Venue.Tick.Cell} {out : Venue.Tick.Change} {src dst : Site}

theorem replace (rows : List Raw) (raw : Raw) :
    (Venue.Tick.replace rows raw).map (·.account.key) = rows.map (·.account.key) := by
  rw [Venue.Tick.replace,List.map_map]
  apply List.map_congr_left
  intro x _
  simp only [Function.comp_apply,beq_iff_eq]
  split <;> grind only

theorem names (a b : Site) (rows : List Raw) (c d : Venue.Tick.Cell) :
    (TickRule.change a b rows c d).pages.map (·.account.key) = rows.map (·.account.key) := by
  unfold TickRule.change
  split <;> simp only [replace]

theorem lookup (uniq : (rows.map (·.account.key)).Nodup) (mem : item ∈ rows) :
    RiskWire.lookup rows item.account.key = some item := by
  induction rows with
  | nil => contradiction
  | cons x xs ih =>
    rw [List.map_cons,List.nodup_cons] at uniq
    rcases List.mem_cons.mp mem with eq|tail
    · subst x;simp [RiskWire.lookup]
    · have ne : x.account.key ≠ item.account.key := fun eq =>
        uniq.1 (List.mem_map.mpr ⟨item,tail,eq.symm⟩)
      simpa [RiskWire.lookup,ne] using ih uniq.2 tail

theorem migrated (land : Landed D s t ctx r cap e a rows plan k dest old raw)
    (ok : placement e a rows plan = some out) :
    out.pages.map (·.account.key) = (journal plan rows).map (·.account.key) := by
  obtain ⟨c,d,_,rfl⟩ := (TickAgreement.host land.context land.pages).mp ((land.model out).mp ok)
  exact names ..

theorem lengths (x : src.raw.data.length = 4393) (y : dst.raw.data.length = 4393)
    (i : src.loc.offset < 64) (j : dst.loc.offset < 64) (c d : Venue.Tick.Cell) :
    (source src dst c d).data.length = 4393 ∧ (final src dst c d).data.length = 4393 := by
  have prior := (TickRevisit.sizes x i c).2.2
  have mid : (middle src dst c).data.length = 4393 := by
    unfold middle
    split
    · exact prior
    · exact y
  have last := (TickRevisit.sizes mid j d).2.2
  refine ⟨?_,last⟩
  unfold source
  split
  · exact last
  · exact prior

theorem data (land : Landed D s t ctx r cap e a rows plan k dest old raw)
    (site : Site) (h : Resolved e a.layout (shard a) (journal plan rows) site) :
    D.size site.raw.account.key = 4393 ∧ BytesAt t (D.ptr site.raw.account.key) site.raw.data := by
  have mem := (RiskWire.lookup_bound h.lookup).1
  exact ⟨(land.bank.sz _ mem).trans h.size,
    CollectPoolLocator.original (d:=D) land.bank.view.tab land.bank.atPtr _ mem⟩

end Program.LaneCashPageNames
