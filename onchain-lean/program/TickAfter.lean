import TickMemberTag

namespace Program.TickAfter
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage Portfolio
open TickMemberImage TickMemberRead TickMemberTag

/-! The reservation guard precedes member construction. A live member
must find a page before the final revision check. -/
def held (raw : Raw) := word raw 137 == 0 || orders raw

def last (rec : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU64 rec 108) != 0xffffffffffffffff) 6010

def page (ctx rec : Ptr) (indexed : Bool) : SolanaM Unit := do
  if indexed then
    storeU64 ctx 424 (← Tick.page ctx rec (ctx+328))
  last rec

def make (ctx p cash width : Ptr) :=
  Tick.memberImage (ctx+328) p (ctx+160) cash width

structure Inputs (s : SvmState) (ctx rec p layout width : Ptr) (raw : Raw) (x : Row) : Prop where
  pos : Position s p ctx raw x
  prepared : CollectProgress.SlotData s (ctx+160) x
  widthWord : s.readU64 (layout+46) = width
  widthOk : 0 < width.toNat ∧ width.toNat ≤ 1000000000000000
  sep : ctx.toNat+432 ≤ rec.toNat
  endRec : rec.toNat+124 ≤ 2^64

variable {s t u : SvmState} {ctx rec p layout cash width : Ptr} {raw : Raw} {x : Row}
  (h : Inputs s ctx rec p layout width raw x)

include h in
theorem route (cash : Ptr) :
    Tick.after ctx rec p layout cash s = (do
      SolanaM.require (held raw) 6012
      make ctx p cash width
      page ctx rec ((← loadU8 (ctx+328) 0) == 1) : SolanaM Unit) s := by
  have sz := h.pos.size
  have read : s.readU64 (p+137) = word raw 137 := OwnerRead.wordAt h.pos.bytes 137 (by omega)
  have ord := (TickMemberRead.reads h.pos).2.1
  rewrite [Tick.after,CollectSequence.bind (show loadU64 p 137 s = .ok (word raw 137) s by
    rw [← read];rfl),CollectSequence.bind (show loadU32 p 145 s = .ok (s.readU32 (p+145)) s by rfl),ord]
  have eq : (word raw 137 == 0 || orders raw) = held raw := rfl
  rewrite [eq]
  cases held raw with
  | false =>
    have stop : SolanaM.require false 6012 s = .err 6012 s := rfl
    rw [CollectSequence.refused stop,CollectSequence.refused stop]
  | true =>
    have pass : SolanaM.require true 6012 s = .ok () s := rfl
    rewrite [CollectSequence.bind pass,CollectSequence.bind pass,CollectSequence.bind
      (show loadU64 layout 46 s = .ok width s by rw [← h.widthWord];rfl)]
    rfl

include h in
theorem reserved (no : held raw = false) (cash : Ptr) :
    Tick.after ctx rec p layout cash s = .err 6012 s := by
  rw [route h,no];rfl

include h in
theorem finish (go : held raw = true) (op : make ctx p cash width s = .ok () t) :
    Tick.after ctx rec p layout cash s = page ctx rec (tag x.leg (orders raw) == 1) t := by
  have tagEq := (TickMemberTag.entry (updated h.pos h.widthOk h.prepared) op).1
  rw [TickMemberTag.same] at tagEq
  rw [route h,go,CollectSequence.bind (show SolanaM.require true 6012 s = .ok () s by rfl),
    CollectSequence.bind op,CollectSequence.bind (show loadU8 (ctx+328) 0 t =
      .ok (tag x.leg (orders raw)) t by rw [← tagEq];simp only [loadU8,rawLoadU8,UInt64.add_zero])]

include h in
theorem decision :
    Tick.after ctx rec p layout cash s = .ok () u ↔ held raw = true ∧
      ∃ t, make ctx p cash width s = .ok () t ∧
        page ctx rec (tag x.leg (orders raw) == 1) t = .ok () u := by
  cases go : held raw
  · rw [reserved h go];simp
  simp only [true_and]
  cases op : make ctx p cash width s with
  | ok a t =>
    cases a
    rw [finish h go op]
    simp
  | err code t =>
    rw [route h,go,CollectSequence.bind (show SolanaM.require true 6012 s = .ok () s by rfl),
      CollectSequence.refused op]
    simp

theorem revision (s : SvmState) (rec : Ptr) :
    last rec s = if s.readU64 (rec+108) = 0xffffffffffffffff then .err 6010 s else .ok () s := by
  by_cases h : s.readU64 (rec+108) = 0xffffffffffffffff <;>
    simp [last,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,SolanaM.require,h] <;> rfl

include h in
theorem noPage (go : held raw = true) (op : make ctx p cash width s = .ok () t)
    (off : orders raw = true ∨ x.leg.q = 0) :
    Tick.after ctx rec p layout cash s =
      if s.readU64 (rec+108) = 0xffffffffffffffff then .err 6010 t else .ok () t := by
  have disable : (tag x.leg (orders raw) == 1) = false := by
    apply Bool.eq_false_iff.mpr
    rw [ne_eq,beq_iff_eq,indexed]
    grind
  have keep := (TickMemberTag.entry (updated h.pos h.widthOk h.prepared) op).2.2
  have cap := h.endRec
  have sep := h.sep
  have d : (ctx+328).toNat = ctx.toNat+328 := u64_add_ofNat_toNat_noWrap (k := 328) (by omega)
  have rev : (rec+108).toNat = rec.toNat+108 := u64_add_ofNat_toNat_noWrap (k := 108) (by omega)
  have same : t.readU64 (rec+108) = s.readU64 (rec+108) := by
    apply MemBytes.readU64_of_mem_eq (by omega)
    intro i lo hi
    exact keep i (by omega)
  rw [finish h go op,disable,show page ctx rec false t = last rec t by rfl,revision,same]

include h in
theorem indexedPage (go : held raw = true) (op : make ctx p cash width s = .ok () t)
    (onPage : orders raw = false ∧ x.leg.q ≠ 0) :
    Tick.after ctx rec p layout cash s = .ok () u ↔
    ∃ ptr v, Tick.page ctx rec (ctx+328) t = .ok ptr v ∧
      u = v.writeU64 (ctx+424) ptr ∧ u.readU64 (rec+108) ≠ 0xffffffffffffffff := by
  have active : (tag x.leg (orders raw) == 1) = true := beq_iff_eq.mpr ((indexed ..).mpr onPage)
  rw [finish h go op,active]
  simp only [page,ite_true,bind_ok_iff,OwnerContext.one,storeU64,rawStoreU64,SvmStep.ok.injEq]
  simp only [revision]
  grind

end Program.TickAfter
