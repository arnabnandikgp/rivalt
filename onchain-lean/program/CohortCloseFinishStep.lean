import CohortCloseReceiver
import FlatDefaultChain

namespace Program.CohortCloseFinishStep
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open FlatDefaultChain (Chain)
open CollectSequence (bind)
variable {s t u : SvmState} {p q : Ptr} {d a m : Bytes}
variable {i j : Nat}

def Room (d : Bytes) (i : Nat) := Wire.read d i 8 + 1 < 2^64
def update (d : Bytes) (i : Nat) (n : Nat) := put d i (encode 8 (n+1))

theorem guard (h : Chain s t p a d j) (fit : i+8 ≤ a.length) (later : j ≤ i) :
    (t.readU64 (p+UInt64.ofNat i) != 0xffffffffffffffff) = true ↔ Room a i := by
  have old := read64 h.out.data i (by rw [h.len];exact fit)
  rw [h.tail i 8 later] at old
  have := (t.readU64 (p+UInt64.ofNat i)).toNat_lt
  rw [bne_iff_ne,ne_eq,← UInt64.toNat_inj,show (0xffffffffffffffff:Ptr).toNat = 2^64-1 by rfl]
  unfold Room
  omega

theorem checked (h : Chain s t p a d j) (fit : i+8 ≤ a.length) (later : j ≤ i)
    (ok : Room a i) :
    ∃ u, Owner.bump p (UInt64.ofNat i) t = .ok () u ∧
      Chain s u p a (update d i (Wire.read a i 8)) (i+8) := by
  obtain ⟨u,run,out⟩ := h.bump i fit ok later
  refine ⟨u,?_,out⟩
  rw [Owner.bump,bind (RouteRule.wordLoad ..),(guard h fit later).mpr ok]
  exact run

theorem denied (h : Chain s t p a d j) (fit : i+8 ≤ a.length) (later : j ≤ i)
    (bad : ¬Room a i) :
    Owner.bump p (UInt64.ofNat i) t = .err 6010 t := by
  rw [Owner.bump,bind (RouteRule.wordLoad ..),Bool.eq_false_iff.mpr (mt (guard h fit later).mp bad)]
  rfl

def Apart (p : Ptr) (n : Nat) (q : Ptr) (k : Nat) :=
  p.toNat+n ≤ q.toNat ∨ q.toNat+k ≤ p.toNat

theorem Apart.swap (h : Apart p i q j) : Apart q j p i := h.symm

theorem retain (h : Chain s t p a d j) (im : BytesAt s q m)
    (sep : Apart p a.length q m.length) : BytesAt t q m := by
  refine ⟨im.fits,?_⟩
  intro i hi
  have width := im.fits
  have offset : (q+UInt64.ofNat i).toNat = q.toNat+i := u64_add_ofNat_toNat_noWrap (by omega)
  rw [h.out.frame _ (by rw [h.len];unfold inSpanNat;unfold Apart at sep;omega),im.data _ hi]

end Program.CohortCloseFinishStep
