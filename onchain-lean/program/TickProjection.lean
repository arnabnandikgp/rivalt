import TickAgreement

namespace Program.TickProjection
open LeanSVM Venue CashAccounts CashWire Governance TickCell TickPath TickDirectory TickRule TickAgreement

/-! Identify both resulting page images by key, including when both
logical lookups name one physical account. -/
variable {e : Env} {l rec : Raw} {xs : List Raw} {a b : Site} {cap : Ptr}
    {c d : Venue.Tick.Cell}

theorem key (pages : Pages a b) (c d : Venue.Tick.Cell) :
    (final a b c d).account.key = b.raw.account.key := by
  rw [final,Venue.Tick.pageIdentity,middle]
  split
  · next eq => rw [Venue.Tick.pageIdentity,pages.same eq]
  · rfl

theorem destination (h : Context e l rec xs a b cap) (pages : Pages a b) (c d : Venue.Tick.Cell) :
    RiskWire.lookup (change a b xs c d).pages b.raw.account.key = some (final a b c d) := by
  have id := key pages c d
  unfold change
  split
  · rw [lookup,h.dest.lookup,Option.map_some,id,ite_eq_left (by simp)]
  · have mid : RiskWire.lookup (Venue.Tick.replace xs (Venue.Tick.writeCell a.raw a.loc c))
        b.raw.account.key = some (middle a b c) := by
      have upd := (updated h.old h.dest pages h.keys c).lookup
      change RiskWire.lookup _ (middle a b c).account.key = some (middle a b c) at upd
      change (middle a b c).account.key = b.raw.account.key at id
      rw [id] at upd
      exact upd
    rw [lookup,mid,Option.map_some]
    split
    · rfl
    · next bad => exact False.elim (bad (beq_iff_eq.mpr rfl))

theorem keep (xs : List Raw) (y : Raw) (k : Key) (no : k ≠ y.account.key) :
    RiskWire.lookup (Venue.Tick.replace xs y) k = RiskWire.lookup xs k := by
  rw [lookup]
  cases op : RiskWire.lookup xs k with
  | none => rfl
  | some x => rw [Option.map_some,ite_eq_right (by rw [(RiskWire.lookup_bound op).2];exact mt beq_iff_eq.mp no)]

theorem origin (h : Context e l rec xs a b cap) (pages : Pages a b) (c d : Venue.Tick.Cell) :
    RiskWire.lookup (change a b xs c d).pages a.raw.account.key = some (source a b c d) := by
  by_cases eq : a.p = b.p
  · have id := congrArg (fun raw : Raw => raw.account.key) (pages.same eq)
    change a.raw.account.key = b.raw.account.key at id
    rw [source,ite_eq_left eq,id,destination h pages]
  · have ne := mt h.keys eq
    have loc := fun he => eq (pages.staying.mp he).1
    have no : a.raw.account.key ≠ (final a b c d).account.key := by rw [key pages];exact ne
    simp only [change,ite_eq_right loc,source,ite_eq_right eq]
    rw [keep _ _ _ no,lookup,h.old.lookup,Option.map_some,ite_eq_left (by exact beq_iff_eq.mpr rfl)]

theorem other (pages : Pages a b) (xs : List Raw) (c d : Venue.Tick.Cell) (k : Key)
    (left : k ≠ a.raw.account.key) (right : k ≠ b.raw.account.key) :
    RiskWire.lookup (change a b xs c d).pages k = RiskWire.lookup xs k := by
  have no : k ≠ (final a b c d).account.key := by rw [key pages];exact right
  unfold change
  split
  · exact keep _ _ _ no
  · exact (keep _ _ _ no).trans (keep _ _ _ left)

end Program.TickProjection
