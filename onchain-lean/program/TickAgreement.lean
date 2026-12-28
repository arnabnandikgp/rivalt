import TickRule

namespace Program.TickAgreement
open LeanSVM Venue Wire CashWire Governance TickCell TickPath TickDirectory TickRule

/-! Use the intermediate page in the host search. Reconcile even the
duplicate key in the host's used list for two offsets on one page. -/
structure Context (e : Env) (l rec : Raw) (xs : List Raw) (a b : Site) (cap : Ptr) : Prop where
  record : Indexed l rec a b cap
  old : Resolved e l (shard rec) xs a
  dest : Resolved e l (shard rec) xs b
  keys : a.raw.account.key = b.raw.account.key → a.p = b.p
  occupied : TickCell.occupied a.raw a.loc.offset
  valid : TickInspect.valid (entry a.raw a.loc.offset) a.x.q
  members : a.loc = b.loc → ∃ ms, TickRemainder.Funds (entry a.raw a.loc.offset) (a.x::ms)
  bound : a.loc ≠ b.loc → Venue.Tick.envelope (entry b.raw b.loc.offset) = true

variable {e : Env} {l rec : Raw} {xs : List Raw} {a b : Site} {cap : Ptr}
    {c : Venue.Tick.Cell} {out : Venue.Tick.Change}

theorem absent {n : Nat} (p : Resolved e l n xs a) (bad : ¬ occupied a.raw a.loc.offset) :
    Venue.Tick.find e l n a.loc xs = none := by
  have no : Venue.Tick.page e l n a.loc a.raw = none := by
    cases eq : Venue.Tick.page e l n a.loc a.raw with
    | none => rfl
    | some y => exact False.elim (bad ((TickCell.host p.signed p.off y).mp eq).2.1)
  simp [Venue.Tick.find,p.key,p.lookup,no]

theorem same (h : Context e l rec xs a b cap) (pages : Pages a b)
    (eq : a.loc = b.loc) (rem : Venue.Tick.remove (entry a.raw a.loc.offset) a.x
      (generation rec) = some c) :
    step e l rec xs a b cap c = some out ↔
      ∃ d, TickTransit.accepts a b (generation rec) cap c d ∧ change a b xs c d = out := by
  have yes := (TickAdmission.acceptsRemoval h.occupied h.valid (h.members eq)).mpr rem
  obtain ⟨_,_,_,image⟩ := stayed pages h.old.size h.old.off eq yes
  simp only [step,change,ite_eq_left eq,Option.bind_eq_bind,Option.bind_eq_some_iff,Option.some.injEq,Option.pure_def,TickTransit.accepts,
    yes,true_and,TickAdmission.same pages h.old.size h.old.off eq yes,image]

theorem different (h : Context e l rec xs a b cap) (pages : Pages a b)
    (ne : a.loc ≠ b.loc) (rem : Venue.Tick.remove (entry a.raw a.loc.offset) a.x
      (generation rec) = some c) :
    step e l rec xs a b cap c = some out ↔
      ∃ d, TickTransit.accepts a b (generation rec) cap c d ∧ change a b xs c d = out := by
  have upd := updated h.old h.dest pages h.keys c
  have mid := moved pages h.old.size h.old.off h.dest.off ne c
  have id : (middle a b c).account = b.raw.account := by
    unfold middle
    split
    · next eq => rw [Venue.Tick.pageIdentity,pages.same eq]
    · rfl
  have arr := fun d => TickAdmission.different (cap := cap) (c := c) (d := d)
    pages h.old.size h.old.off h.dest.off ne (h.bound ne)
  by_cases occ : occupied b.raw b.loc.offset
  · have ok : Venue.Tick.find e l (shard rec) b.loc
        (Venue.Tick.replace xs (Venue.Tick.writeCell a.raw a.loc c)) =
        some (middle a b c,entry b.raw b.loc.offset) := by
      rw [← mid.1]
      exact found upd (mid.2.mpr occ)
    simp [step,ne,ok,id,guard,Option.bind_eq_some_iff,TickTransit.accepts,TickDeparture.accepts,
      h.occupied,h.valid,rem,arr,occ,change,final,and_assoc]
  · have no : Venue.Tick.find e l (shard rec) b.loc
        (Venue.Tick.replace xs (Venue.Tick.writeCell a.raw a.loc c)) = none :=
      absent (a := {b with raw := middle a b c}) upd (mt mid.2.mp occ)
    simp [step,ne,no,TickTransit.accepts,arr,occ]

theorem host (h : Context e l rec xs a b cap) (pages : Pages a b) :
    Venue.Tick.migrate e l rec xs a.x b.x false = some out ↔
      ∃ c d, TickTransit.accepts a b (generation rec) cap c d ∧ change a b xs c d = out := by
  rw [rule h.record h.old h.occupied,Option.bind_eq_bind,Option.bind_eq_some_iff]
  have next (c : Venue.Tick.Cell) (rem : Venue.Tick.remove (entry a.raw a.loc.offset) a.x
      (generation rec) = some c) :
      step e l rec xs a b cap c = some out ↔
        ∃ d, TickTransit.accepts a b (generation rec) cap c d ∧ change a b xs c d = out := by
    by_cases eq : a.loc = b.loc
    · exact same h pages eq rem
    · exact different h pages eq rem
  constructor
  · rintro ⟨c,rem,op⟩
    exact ⟨c,(next c rem).mp op⟩
  · rintro ⟨c,d,ok,eq⟩
    have rem := ok.1.2.2.1
    exact ⟨c,rem,(next c rem).mpr ⟨d,ok,eq⟩⟩

end Program.TickAgreement
