import PlacementAdverse

namespace Program.PlacementArea
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open WideMemory (Fits Apart value Stored)
open FundScratch (cell Tail)
open PlacementClaim (Fields)
open Portfolio (Row)
variable {s t u : SvmState} {p slot a : Ptr} {x : Row}

def Space (p : Ptr) := p.toNat+96 ≤ 2^64

structure Frame (s t : SvmState) (p : Ptr) : Prop where
  keep : ∀ j : Ptr, (j.toNat < p.toNat ∨ p.toNat+96 ≤ j.toNat) → t.mem j = s.mem j
  level : t.stackSp = s.stackSp
  quiet : traceOf t = traceOf s

theorem Space.pos (h : Space p) (i : Nat) (bound : i < 6) :
    (cell p p i).toNat = p.toNat+16*i := by
  unfold Space at h
  match i with
  | 0 => simp [cell]
  | 1 => exact u64_add_ofNat_toNat_noWrap (k := 16) (by omega)
  | 2 => exact u64_add_ofNat_toNat_noWrap (k := 32) (by omega)
  | 3 => exact u64_add_ofNat_toNat_noWrap (k := 48) (by omega)
  | 4 => exact u64_add_ofNat_toNat_noWrap (k := 64) (by omega)
  | 5 => exact u64_add_ofNat_toNat_noWrap (k := 80) (by omega)
  | _+6 => omega

theorem Space.fit (h : Space p) (i : Nat) (bound : i < 6 := by decide) : Fits (cell p p i) := by
  unfold Fits
  rw [h.pos i bound]
  unfold Space at h;omega

theorem Space.sep (h : Space p) (i j : Nat) (a : i < 6 := by decide)
    (b : j < 6 := by decide) (c : i ≠ j := by decide) : Apart (cell p p i) (cell p p j) := by
  unfold Apart
  rw [h.pos i a,h.pos j b]
  omega

theorem Space.step (h : Space p) (i : Nat) {n : Nat} (out : Stored s t (cell p p i) n)
    (bound : i < 6 := by decide) : Frame s t p := by
  refine ⟨fun j ok => out.keep j ?_,out.level,out.quiet⟩
  unfold WideMemory.Outside inSpanNat
  rw [h.pos i bound]
  omega

theorem Frame.thenDo (first : Frame s t p) (second : Frame t u p) : Frame s u p :=
  ⟨fun j h => (second.keep j h).trans (first.keep j h),
    second.level.trans first.level,second.quiet.trans first.quiet⟩

theorem Frame.tail (f : Frame s t p) : Tail s t (p.toNat+96) :=
  ⟨fun j h => f.keep j (.inr h),f.level,f.quiet⟩

structure Layout (p slot a : Ptr) : Prop where
  slotLo : p.toNat+96 ≤ slot.toNat
  slotHi : slot.toNat+76 ≤ 2^64
  riskLo : p.toNat+96 ≤ a.toNat
  riskHi : a.toNat+243 ≤ 2^64

theorem Layout.below (h : Layout p slot a) : PlacementClaim.Below (p+64) slot a := by
  obtain ⟨_,_,_,_⟩ := h
  have off : (p+64).toNat = p.toNat+64 := u64_add_ofNat_toNat_noWrap (k := 64) (by omega)
  constructor <;> omega

theorem fieldsAbove (h : Tail s t (p.toNat+96)) (area : Layout p slot a)
    (f : Fields s slot a x) : Fields t slot a x := by
  obtain ⟨_,_,_,_⟩ := area
  have same (i : Nat) (cap : i ≤ 60) :
      value t (slot+UInt64.ofNat i) = value s (slot+UInt64.ofNat i) := by
    have off : (slot+UInt64.ofNat i).toNat = slot.toNat+i :=
      u64_add_ofNat_toNat_noWrap (k := i) (by omega)
    exact WideMemory.unchanged (by unfold Fits;omega) (fun j lo _ => h.keep j (by omega))
  have q : (slot+4).toNat = slot.toNat+4 := u64_add_ofNat_toNat_noWrap (k := 4) (by omega)
  have r : (a+181).toNat = a.toNat+181 := u64_add_ofNat_toNat_noWrap (k := 181) (by omega)
  constructor
  · rw [← f.leg,CollectLeg.leg,h.word (by omega) (by omega)]
    erw [same 12 (by decide),same 44 (by decide),same 60 (by decide),same 28 (by decide)]
    rfl
  · rw [← f.index,WideMemory.unchanged (t:=t) (s:=s) (by unfold Fits;omega : Fits (a+181))
      (fun j lo _ => h.keep j (by omega))]

theorem Frame.fields (h : Frame s t p) (area : Layout p slot a)
    (f : Fields s slot a x) : Fields t slot a x := fieldsAbove h.tail area f

end Program.PlacementArea
