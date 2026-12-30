import LaneCashSerialInput

namespace Program.LaneCashMetadata
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts Request)
open LaneCashPlan (Plan)
open LaneCashHost (placement)
open Governance (Env)
open LaneCashEvents (first)
open LaneCashOutcome (updated)
open LaneCashSerialInput (data)
open LaneCashPageNames (lookup)
variable {a : Accounts} {rows : List Raw} {e : Env} {plan : Plan} {req : Request}
    {out : Venue.Tick.Change} {p : Ptr} {xs : List SerializedAccSpec} {keys : Nat → Key} {n : Nat}
    {x y item : Raw} {loc : Venue.Tick.Location} {c : Venue.Tick.Cell}

def header (x : Raw) := {x with data := []}

def Unique (xs : List Raw) := (xs.map (·.account.key)).Nodup

theorem same (unique : Unique rows) (left : x ∈ rows) (right : y ∈ rows)
    (key : x.account.key = y.account.key) : x = y := by
  have hit := lookup unique left
  rw [key,lookup unique right] at hit
  exact Option.some.inj hit.symm

theorem nodup {xs' : List Raw} (unique : Unique rows) (eq : xs'.map header = rows.map header) :
    Unique xs' := by
  have keys := congrArg (List.map (fun a => a.account.key)) eq
  rw [List.map_map,List.map_map] at keys
  unfold Unique
  change xs'.map (·.account.key) = rows.map (·.account.key) at keys
  rw [keys]
  exact unique

theorem journal (unique : Unique rows) (ok : LaneCashPlan.plan e a rows req = some plan) :
    (LaneCashPlan.journal plan rows).map header = rows.map header := by
  by_cases zero : plan.credit = 0
  · rw [(LaneCashEffects.unpaid ok zero).2.1]
  obtain ⟨_,l,p,y,found,paid,_⟩ := LaneCashEffects.required ok (Nat.pos_of_ne_zero zero)
  obtain ⟨left,right⟩ := LaneCashRetained.present found
  rw [LaneCashPlan.journal,paid]
  change (LaneCashRows.paidRows ⟨l,p,y⟩ rows).map header = _
  rw [LaneCashRows.mapped,List.map_map]
  apply List.map_congr_left
  intro x mem
  simp only [Function.comp_apply,LaneCashRows.update]
  split
  · next eq => rw [same unique mem right eq];rfl
  split
  · next eq => rw [same unique mem left eq];rfl
  rfl

theorem page {l : Raw} (unique : Unique rows)
    (hit : Venue.Tick.find e l n loc rows = some (item,c))
    (update : Venue.Tick.Cell) :
    (Venue.Tick.replace rows (Venue.Tick.writeCell item loc update)).map header =
      rows.map header := by
  simp [Venue.Tick.find,Option.bind_eq_some_iff] at hit
  obtain ⟨_,_,sel,_⟩ := hit
  have found := (RiskWire.lookup_bound sel).1
  rw [Venue.Tick.replace,List.map_map]
  apply List.map_congr_left
  intro x mem
  simp only [Function.comp_apply,Venue.Tick.pageIdentity,beq_iff_eq]
  split
  · next eq => rw [same unique mem found eq];rfl
  rfl

theorem pages (unique : Unique rows) (ok : LaneCashPlan.plan e a rows req = some plan)
    (placed : placement e a rows plan = some out) : out.pages.map header = rows.map header := by
  have prefixEq := journal unique ok
  have uniq := nodup unique prefixEq
  simp [placement,guard,Option.bind_eq_some_iff] at placed
  obtain ⟨_,move,_⟩ := placed
  unfold Venue.Tick.migrate at move
  simp only [Option.bind_eq_bind,Option.bind_eq_some_iff] at move
  obtain ⟨_,_,op⟩ := move
  split at op
  · simp [guard,Option.bind_eq_some_iff] at op
    obtain ⟨_,rfl⟩ := op
    exact prefixEq
  split at op
  · simp [guard,Option.bind_eq_some_iff] at op
    obtain ⟨_,rfl⟩ := op
    exact prefixEq
  simp [guard,Option.bind_eq_some_iff,Prod.exists] at op
  obtain ⟨_,_,_,_,src,left,_,act⟩ := op
  split at act <;> simp [Option.bind_eq_some_iff,Prod.exists] at act
  · obtain ⟨updated,_,rfl⟩ := act
    exact (page uniq src updated).trans prefixEq
  · obtain ⟨_,_,_,dst,_,updated,_,rfl⟩ := act
    have first := page uniq src left
    exact (page (nodup uniq first) dst updated).trans (first.trans prefixEq)

end Program.LaneCashMetadata
