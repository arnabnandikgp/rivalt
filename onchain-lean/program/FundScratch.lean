import FundDeviation

namespace Program.FundScratch
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage WideMemory Epoch OwnerEvents FundDepth FundSpec

/-! Six scratch registers followed by the two outputs and their denominator.
The caller can keep the rest of its frame live during the computation. -/
def cell (p q : Ptr) : Nat → Ptr
  | 0 => p
  | 1 => p+16
  | 2 => p+32
  | 3 => p+48
  | 4 => p+64
  | 5 => p+80
  | 6 => q
  | 7 => q+16
  | _ => q+32

structure Layout (p q : Ptr) : Prop where
  apart : p.toNat+96 ≤ q.toNat
  room : q.toNat+48 ≤ 2^64

structure Tail (s t : SvmState) (n : Nat) : Prop where
  keep : ∀ x : Ptr, n ≤ x.toNat → t.mem x = s.mem x
  level : t.stackSp = s.stackSp
  quiet : traceOf t = traceOf s

variable {p q : Ptr} {s t u : SvmState} {n : Nat}

theorem Layout.pos (h : Layout p q) (i : Nat) (lim : i < 9) :
    (cell p q i).toNat = if i < 6 then p.toNat+16*i else q.toNat+16*(i-6) := by
  have l := h.apart
  have r := h.room
  match i with
  | 0 => simp [cell]
  | 1 => exact u64_add_ofNat_toNat_noWrap (k := 16) (by omega)
  | 2 => exact u64_add_ofNat_toNat_noWrap (k := 32) (by omega)
  | 3 => exact u64_add_ofNat_toNat_noWrap (k := 48) (by omega)
  | 4 => exact u64_add_ofNat_toNat_noWrap (k := 64) (by omega)
  | 5 => exact u64_add_ofNat_toNat_noWrap (k := 80) (by omega)
  | 6 => simp [cell]
  | 7 => exact u64_add_ofNat_toNat_noWrap (k := 16) (by omega)
  | 8 => exact u64_add_ofNat_toNat_noWrap (k := 32) (by omega)
  | _+9 => omega

theorem Layout.below (h : Layout p q) (i : Nat) (lim : i < 9 := by decide) :
    (cell p q i).toNat+16 ≤ q.toNat+48 := by
  have a := h.apart
  rw [h.pos i lim];split <;> omega

theorem Layout.fit (h : Layout p q) (i : Nat) (lim : i < 9 := by decide) :
    Fits (cell p q i) := Nat.le_trans (h.below i lim) h.room

theorem Layout.sep (h : Layout p q) (i j : Nat) (a : i < 9 := by decide)
    (b : j < 9 := by decide) (c : i ≠ j := by decide) :
    Apart (cell p q i) (cell p q j) := by
  have l := h.apart
  unfold Apart
  rw [h.pos i a,h.pos j b]
  split <;> split <;> omega

theorem Layout.divide (h : Layout p q) :
    WideScan.Layout q (q+16) (p+64) (p+80) (q+32) :=
  ⟨⟨h.fit 6,h.fit 7,h.fit 4,h.fit 8,h.sep 6 7,h.sep 6 4,h.sep 6 8,h.sep 7 4,h.sep 7 8⟩,
    h.fit 5,h.sep 6 5,h.sep 7 5⟩

theorem Tail.thenTail (a : Tail s t n) (b : Tail t u n) : Tail s u n :=
  ⟨fun x i => (b.keep x i).trans (a.keep x i),b.level.trans a.level,b.quiet.trans a.quiet⟩

theorem stored {v : Nat} (a : Stored s t p v) (small : p.toNat+16 ≤ n) : Tail s t n :=
  ⟨fun x i => a.keep x (by unfold Outside inSpanNat;omega),a.level,a.quiet⟩

theorem Tail.word (h : Tail s t n) (above : n ≤ p.toNat) (fits : p.toNat+8 ≤ 2^64) :
    t.readU64 p = s.readU64 p :=
  MemBytes.readU64_of_mem_eq fits (fun x lo _ => h.keep x (by omega))

end Program.FundScratch
