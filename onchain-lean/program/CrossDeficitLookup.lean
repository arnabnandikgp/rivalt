import CrossDeficitMask
import CollectTracked

namespace Program.CrossDeficitLookup
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open Governance (field asBytes)
open AccountView (keyPtr dataPtr)
open StartRule (Runtime)
open OrderRule (Row)
open AdlPermitRule (pda linked current address)
open MarketReservesRule (typed)
open CrossDeficitRule
variable {rt : Runtime} {slot : UInt64} {b : Bundle} {ix : Bytes} {rest : List Row}
    {xs ys : List Item} {x : Item}

open CrossDeficitMask (tracked)
variable {s t u : SvmState} {ctx seeds n q bits : Ptr} {k : Key} {keys : List Key} {r : Row}

theorem before : tracked bits rest keys ↔
    CollectMask.Tracked bits (rest.map (·.raw)) keys := by
  simp only [tracked,CollectMask.Tracked,List.getElem?_map,Option.map_eq_some_iff]
  refine forall_congr' fun j => iff_congr Iff.rfl ⟨?_,?_⟩
  · rintro ⟨r,hit,mem⟩
    exact ⟨_,⟨r,hit,rfl⟩,mem⟩
  · rintro ⟨_,⟨r,hit,rfl⟩,mem⟩
    exact ⟨r,hit,mem⟩

theorem principal (rest : List Row) (k : Key) :
    RiskWire.lookup (rest.map (·.raw)) k = (lookup rest k).map (·.raw) := by
  simp only [RiskWire.lookup,lookup,List.find?_map]
  rfl

theorem start (rest : List Row) : tracked 0 rest [] :=
  before.mpr (CollectTracked.empty _)

theorem found (pdaOp : CollectLookup.derive ctx seeds n s = .ok q t)
    (selected : CollectLookup.Readable t ctx q (rest.map (·.raw)) k)
    (hit : lookup rest k = some r)
    (unique : (rest.map (·.raw.account.key)).Nodup)
    (prior : tracked (t.readU64 (ctx+32)) rest keys) :
    ∃ addr u, Collect.lookup ctx seeds n s = .ok addr u ∧ CollectSearch.Entry t addr r.raw ∧
      tracked (u.readU64 (ctx+32)) rest (k::keys) ∧ CollectSearch.Stable t u := by
  have id : RiskWire.lookup (rest.map (·.raw)) k = some r.raw := by
    rw [principal,hit];rfl
  have nodup : ((rest.map (·.raw)).map (·.account.key)).Nodup := by
    rw [List.map_map]
    exact unique
  obtain ⟨addr,u,op,img,marks,same⟩ :=
    CollectTracked.visit pdaOp selected id nodup (before.mp prior)
  exact ⟨addr,u,op,img,before.mpr marks,same⟩

theorem missing (pdaOp : CollectLookup.derive ctx seeds n s = .ok q t)
    (selected : CollectLookup.Readable t ctx q (rest.map (·.raw)) k)
    (miss : lookup rest k = none) :
    Collect.lookup ctx seeds n s = .err 6027 t := by
  have fail := CollectLookup.lookup pdaOp selected
  rw [principal,miss] at fail
  exact fail

theorem repeated (prior : tracked bits rest keys) (again : k ∈ keys) :
    tracked bits rest (k::keys) := by
  intro j
  rw [prior]
  simp only [List.mem_cons]
  grind

theorem visit (prior : tracked bits rest
    (x.risk.raw.account.key::x.state.raw.account.key::used xs)) :
    tracked bits rest (used (xs ++ [x])) := by
  intro j
  rw [prior]
  simp only [used,List.flatMap_append,List.flatMap_cons,List.flatMap_nil,List.append_nil,
    List.mem_append,List.mem_cons,List.not_mem_nil]
  grind

end Program.CrossDeficitLookup
