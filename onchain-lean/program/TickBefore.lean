import TickAfter

namespace Program.TickBefore
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage Portfolio WideMemory
open TickMemberImage TickMemberTag TickMemberRead

/-! The previous location is recomputed before the payment decision.
Only a live position without orders may enter the page lookup. -/
def make (ctx p cash width : Ptr) := Tick.memberImage (ctx+240) p (p+81) cash width

def indexed (ctx r : Ptr) : SolanaM Unit := do
  let old := ctx+240
  SolanaM.require ((← loadU8 r 82) == (← loadU8 old 1) &&
    (← loadU64 r 83) == (← loadU64 old 2) && (← loadU8 r 91) == (← loadU8 old 10) &&
    (← loadU64 r 92) == 1 && (← loadU64 r 100) > 0) 6023
  storeU64 old 19 (← loadU64 r 100)
  let a ← Tick.page ctx r old
  let cell ← Tick.cellAt a old
  SolanaM.require ((← loadU64 cell 4) == (← loadU64 old 19) && (← loadU32 cell 0) > 0) 6023
  storeU64 ctx 416 a

def check (ctx r : Ptr) (idx : UInt8) : SolanaM Unit := do
  SolanaM.require (idx == (← loadU8 r 81)) 6023
  if idx == 2 then
    SolanaM.require (← Wide.zero (r+92)) 6023
  if idx != 1 then return ()
  indexed ctx r

structure Inputs (s : SvmState) (ctx r p layout width : Ptr) (raw : Raw) (x : Row) : Prop where
  pos : Position s p ctx raw x
  widthWord : s.readU64 (layout+46) = width
  widthOk : 0 < width.toNat ∧ width.toNat ≤ 1000000000000000
  sep : ctx.toNat+432 ≤ r.toNat
  endRec : r.toNat+124 ≤ 2^64

variable {s t u : SvmState} {ctx r p layout width : Ptr} {raw : Raw} {x : Row}
    (h : Inputs s ctx r p layout width raw x)

include h in
theorem route :
    Tick.before ctx r p layout s = (do
      make ctx p (word raw 45) width
      check ctx r (← loadU8 (ctx+240) 0) : SolanaM Unit) s := by
  have sz := h.pos.size
  have cash : s.readU64 (p+45) = word raw 45 := OwnerRead.wordAt h.pos.bytes 45 (by omega)
  rewrite [Tick.before,CollectSequence.bind (show loadU64 p 45 s = .ok (word raw 45) s by
    rw [← cash];rfl),CollectSequence.bind (show loadU64 layout 46 s = .ok width s by
    rw [← h.widthWord];rfl)]
  rfl

include h in
theorem start (op : make ctx p (word raw 45) width s = .ok () t) :
    Tick.before ctx r p layout s = check ctx r (tag x.leg (orders raw)) t ∧
    t.readU8 (r+81) = s.readU8 (r+81) ∧ value t (r+92) = value s (r+92) := by
  obtain ⟨id,_,keep⟩ := TickMemberTag.entry (original h.pos h.widthOk) op
  have cap := h.endRec
  have sep := h.sep
  have d : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k := 240) (by omega)
  have off : (r+81).toNat = r.toNat+81 := u64_add_ofNat_toNat_noWrap (k := 81) (by omega)
  have base : (r+92).toNat = r.toNat+92 := u64_add_ofNat_toNat_noWrap (k := 92) (by omega)
  refine ⟨?_,keep _ (by omega),?_⟩
  · rw [route h,CollectSequence.bind op,CollectSequence.bind
      (show loadU8 (ctx+240) 0 t = .ok (tag x.leg (orders raw)) t by
        rw [← id];simp only [loadU8,rawLoadU8,UInt64.add_zero])]
  · apply unchanged (by unfold Fits;omega)
    intro j lo hi
    exact keep j (by omega)

theorem validate (ctx r : Ptr) (idx : UInt8) (t : SvmState) :
    check ctx r idx t =
      if idx = t.readU8 (r+81) ∧ (idx = 2 → value t (r+92) = 0) then
        if idx = 1 then indexed ctx r t else .ok () t
      else .err 6023 t := by
  rewrite [check,CollectSequence.bind (show loadU8 r 81 t = .ok (t.readU8 (r+81)) t by rfl)]
  by_cases same : idx = t.readU8 (r+81)
  · have pass : SolanaM.require (idx == t.readU8 (r+81)) 6023 t = .ok () t := by
      rw [same,beq_self_eq_true];rfl
    rewrite [CollectSequence.bind pass,← same]
    by_cases pending : idx = 2
    · rw [pending]
      by_cases zero : value t (r+92) = 0 <;>
        simp [Bind.bind,SolanaM.bind,SolanaM.require,WideOperation.zero,zero,
          Pure.pure,SolanaM.pure,SolanaM.fail]
    · by_cases live : idx = 1 <;> simp [pending,live] <;> rfl
  · have stop : SolanaM.require (idx == t.readU8 (r+81)) 6023 t = .err 6023 t := by
      rw [Bool.eq_false_iff.mpr (mt beq_iff_eq.mp same)];rfl
    rw [CollectSequence.refused stop,ite_eq_right (show ¬(idx = t.readU8 (r+81) ∧
      (idx = 2 → value t (r+92) = 0)) from fun a => same a.1)]

def current (s : SvmState) (r : Ptr) (raw : Raw) (x : Row) :=
  tag x.leg (orders raw) = s.readU8 (r+81) ∧ (orders raw = true → value s (r+92) = 0)

include h in
theorem classified (op : make ctx p (word raw 45) width s = .ok () t) :
    Tick.before ctx r p layout s =
      if tag x.leg (orders raw) = s.readU8 (r+81) ∧
          (tag x.leg (orders raw) = 2 → value s (r+92) = 0) then
        if tag x.leg (orders raw) = 1 then indexed ctx r t else .ok () t
      else .err 6023 t := by
  obtain ⟨eq,first,last⟩ := start h op
  rw [eq,validate,first,last]

include h in
theorem decision :
    Tick.before ctx r p layout s = .ok () u ↔ current s r raw x ∧
      ∃ t, make ctx p (word raw 45) width s = .ok () t ∧
        (if tag x.leg (orders raw) = 1 then indexed ctx r t else .ok () t) = .ok () u := by
  have pending : tag x.leg (orders raw) = 2 ↔ orders raw = true := by
    cases orders raw <;> by_cases flat : x.leg.q = 0 <;> simp [tag,flat]
  cases op : make ctx p (word raw 45) width s with
  | err code t =>
    rw [route h,CollectSequence.refused op]
    simp
  | ok a t =>
    cases a
    rw [classified h op]
    simp only [pending]
    unfold current
    split
    · rename_i yes
      constructor
      · exact fun last => ⟨yes,t,rfl,last⟩
      · rintro ⟨_,v,eq,last⟩
        cases eq
        exact last
    · rename_i no
      exact ⟨fun bad => by contradiction,fun ok => False.elim (no ok.1)⟩

end Program.TickBefore
