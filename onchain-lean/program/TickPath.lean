import TickRewrite

namespace Program.TickPath
open LeanSVM LeanSVM.Verify Venue Wire CashWire TickCell TickPatch

/-! Physical page aliasing is allowed. Two selected views must share
one image or be disjoint. Their offsets decide whether a generation
is retained only after checking page identity. -/
structure Site where
  p : Ptr
  raw : Raw
  loc : Venue.Tick.Location
  x : Venue.Tick.Member

def apart (a b : Ptr) := a.toNat+4393 ≤ b.toNat ∨ b.toNat+4393 ≤ a.toNat

structure Pages (a b : Site) : Prop where
  same : a.p = b.p → a.raw = b.raw
  separated : a.p ≠ b.p → apart a.p b.p
  staying : a.loc = b.loc ↔ a.p = b.p ∧ a.loc.offset = b.loc.offset

def stay (a b : Site) := decide (a.loc = b.loc)

def middle (a b : Site) (c : Venue.Tick.Cell) :=
  if a.p = b.p then Venue.Tick.writeCell a.raw a.loc c else b.raw

def final (a b : Site) (c d : Venue.Tick.Cell) :=
  Venue.Tick.writeCell (middle a b c) b.loc d

def source (a b : Site) (c d : Venue.Tick.Cell) :=
  if a.p = b.p then final a b c d else Venue.Tick.writeCell a.raw a.loc c

variable {a b : Site} {c d : Venue.Tick.Cell} {g : Nat}

theorem equal (u v : Venue.Tick.Location) : (u == v) = decide (u = v) := by
  cases u
  cases v
  apply Bool.eq_iff_iff.mpr
  simp [BEq.beq,Venue.Tick.instBEqLocation.beq]

theorem pages {e : Governance.Env} {l : Raw} {shard : Nat}
    (left : TickHeader.accepts e a.raw l shard a.loc)
    (right : TickHeader.accepts e b.raw l shard b.loc)
    (pa : Venue.Tick.pageKey e l shard a.loc = some a.raw.account.key)
    (pb : Venue.Tick.pageKey e l shard b.loc = some b.raw.account.key)
    (keys : a.raw.account.key = b.raw.account.key → a.p = b.p)
    (same : a.p = b.p → a.raw = b.raw)
    (sep : a.p ≠ b.p → apart a.p b.p) : Pages a b := by
  refine ⟨same,sep,?_,?_⟩
  · intro eq
    rw [eq,pb] at pa
    exact ⟨keys (Option.some.inj pa).symm,congrArg _ eq⟩
  · rintro ⟨addr,off⟩
    rw [same addr] at left
    have side := left.2.2.2.1.symm.trans right.2.2.2.1
    have page := left.2.2.2.2.2.1.symm.trans right.2.2.2.2.2.1
    change Venue.Tick.Location.mk a.loc.side a.loc.page a.loc.offset = _
    rw [side,page,off]

theorem test (h : Pages a b) (x : a.loc.offset < 64) (y : b.loc.offset < 64) :
    (a.p == b.p && UInt8.ofNat a.loc.offset == UInt8.ofNat b.loc.offset) = stay a b := by
  apply Bool.eq_iff_iff.mpr
  rw [Bool.and_eq_true,beq_iff_eq,beq_iff_eq,stay,decide_eq_true_eq,h.staying,
    ← UInt8.toNat_inj,UInt8.toNat_ofNat',UInt8.toNat_ofNat',Nat.mod_eq_of_lt (by omega : a.loc.offset < 2^8),
    Nat.mod_eq_of_lt (by omega : b.loc.offset < 2^8)]

theorem stayed (h : Pages a b) (sz : a.raw.data.length = 4393)
    (off : a.loc.offset < 64) (eq : a.loc = b.loc)
    (ok : TickDeparture.accepts a.raw a.loc.offset a.x g c) :
    entry (middle a b c) b.loc.offset = c ∧ occupied (middle a b c) b.loc.offset ∧
      0 < c.generation ∧ ∀ d, final a b c d = Venue.Tick.writeCell a.raw a.loc d := by
  obtain ⟨fit,pos⟩ := TickReadback.fits ok
  obtain ⟨x,y⟩ := TickReadback.cell sz off fit
  rw [middle,ite_eq_left (h.staying.mp eq).1,← eq]
  exact ⟨x,y,pos,fun d => by rw [final,middle,ite_eq_left (h.staying.mp eq).1,
    ← eq,TickRewrite.same sz off]⟩

theorem moved (h : Pages a b) (sz : a.raw.data.length = 4393)
    (x : a.loc.offset < 64) (y : b.loc.offset < 64) (ne : a.loc ≠ b.loc) (c : Venue.Tick.Cell) :
    entry (middle a b c) b.loc.offset = entry b.raw b.loc.offset ∧
    (occupied (middle a b c) b.loc.offset ↔ occupied b.raw b.loc.offset) := by
  unfold middle
  split
  · next addr =>
    have off : a.loc.offset ≠ b.loc.offset := fun eq => ne (h.staying.mpr ⟨addr,eq⟩)
    rw [← h.same addr]
    exact TickRevisit.neighbor sz x y off c
  · exact ⟨rfl,Iff.rfl⟩

end Program.TickPath
