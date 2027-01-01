import LaneCashWitnessKinds

namespace Program.LaneCashPageKinds
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts)
open Governance (Env)
open LaneCashPlan (Plan witnesses journal)
open LaneCashReceipt (Allowed)
open LaneCashWitnessKinds (Derived Found)
variable {z : SvmState} {a : Accounts} {rt : LaneCashHost.Runtime} {b d : Ptr} {n used : Nat}
    {x y : Raw} {answer : Option Key} {msg : Bytes} {rows : List Raw} {env : Env} {plan : Plan}
    {k : Key} {loc : Venue.Tick.Location} {cell : Venue.Tick.Cell} {out : Venue.Tick.Change}
    {old new : Venue.Tick.Member} {orders : Bool}

def Page (env : Env) (rows : List Raw) (k : Key) :=
  Derived env k ∧ ∃ x ∈ rows, x.account.key = k ∧ x.data.length = 4393

theorem found (ok : Venue.Tick.find env x n loc rows = some (y,cell)) :
    Page env rows y.account.key := by
  simp [Venue.Tick.find,Option.bind_eq_some_iff] at ok
  obtain ⟨key,derived,selected,checked⟩ := ok
  obtain ⟨inside,name⟩ := RiskWire.lookup_bound selected
  simp [Venue.Tick.pageKey,Option.map_eq_some_iff,Prod.exists] at derived
  simp [Venue.Tick.page,Governance.record,RiskWire.schema,guard,Option.bind_eq_some_iff] at checked
  obtain ⟨bump,answer⟩ := derived
  rw [← name] at answer
  exact ⟨⟨_,bump,answer⟩,y,inside,rfl,by grind only⟩

theorem priorPage (head : Page env rows x.account.key)
    (tail : Page env (Venue.Tick.replace rows (Venue.Tick.writeCell x loc cell)) k) :
    Page env rows k := by
  by_cases same : k = x.account.key
  · exact same.symm ▸ head
  obtain ⟨derived,y,inside,eq,size⟩ := tail
  obtain ⟨z,hz,hit⟩ := List.mem_map.mp inside
  split at hit
  · subst y
    rw [Venue.Tick.pageIdentity] at eq
    exact (same eq.symm).elim
  · subst y
    exact ⟨derived,z,hz,eq,size⟩

theorem pages (op : Venue.Tick.migrate env x y rows old new orders = some out) :
    ∀ k ∈ out.used, Page env rows k := by
  by_cases wait : orders = true
  · simp [Venue.Tick.migrate,wait,guard,Option.bind_eq_some_iff] at op
    obtain ⟨_,_,rfl⟩ := op
    simp
  by_cases flat : old.q = 0
  · simp [Venue.Tick.migrate,wait,flat,guard,Option.bind_eq_some_iff] at op
    obtain ⟨_,_,rfl⟩ := op
    simp
  simp [Venue.Tick.migrate,wait,flat,guard,Option.bind_eq_some_iff,Prod.exists] at op
  obtain ⟨_,_,_,a,c,first,left,_,last⟩ := op
  have src := found first
  split at last <;> simp [Option.bind_eq_some_iff,Prod.exists] at last
  · obtain ⟨_,_,rfl⟩ := last
    simpa using src
  · obtain ⟨_,b,d,second,_,_,_,rfl⟩ := last
    have dst := priorPage src (found second)
    simp only [List.mem_cons,List.not_mem_nil,or_false]
    rintro k (rfl|rfl)
    · exact src
    · exact dst

theorem untouched (page : Page env (Venue.Tick.replace rows x) k) (ne : k ≠ x.account.key) :
    Page env rows k := by
  obtain ⟨d,y,inside,eq,size⟩ := page
  obtain ⟨z,hz,hit⟩ := List.mem_map.mp inside
  split at hit
  · subst y
    exact (ne eq.symm).elim
  · subst y
    exact ⟨d,z,hz,eq,size⟩

theorem journalPage (page : Page env (journal plan rows) k) (ne : k ∉ witnesses plan) :
    Page env rows k := by
  unfold journal at page
  cases hp : plan.paid with
  | none => rw [hp] at page;exact page
  | some pair =>
    simp only [hp] at page
    simp only [witnesses,hp,List.mem_cons,not_or] at ne
    exact untouched (untouched page ne.2.1) ne.1

theorem allRows (ok : Allowed rt a rows msg plan out) :
    ∀ x ∈ rows, Found rt.venue rows x.account.key := by
  intro x mem
  have used := ((LaneCashConservation.counted ok).2.2.1 x.account.key).mpr ⟨x,mem,rfl⟩
  by_cases hit : x.account.key ∈ witnesses plan
  · exact LaneCashWitnessKinds.paid ok.2.2.2.1 _ hit
  have page := pages ok.2.2.2.2.2.2.1 _ ((List.mem_append.mp used).resolve_right hit)
  obtain ⟨d,y,member,name,size⟩ := journalPage page hit
  exact ⟨d,y,member,name,Or.inr (Or.inr (Or.inr (Or.inl size)))⟩

end Program.LaneCashPageKinds
