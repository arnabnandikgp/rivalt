import TickPage
import FundSigned

namespace Program.TickIndex
open LeanSVM LeanSVM.Verify Venue WideMemory

def lots (q : Ptr) : Int := if q.toNat < 2^63 then q.toNat else (q.toNat : Int)-2^64
abbrev short (q : Ptr) := q >= 0x8000000000000000
def amount (q : Ptr) := if short q then 0-q else q
def scale (x : Venue.Tick.Member) (width : Ptr) := x.q.natAbs*width.toNat*1000000
def index (x : Venue.Tick.Member) (width : Ptr) : Int :=
  (x.weight*x.q.sign) / (scale x width : Int)

structure Linked (s : SvmState) (m width : Ptr) (x : Venue.Tick.Member) : Prop where
  quantity : lots (s.readU64 (m+27)) = x.q
  weight : FundSigned.signed (value s (m+43)) = x.weight
  live : 0 < x.q.natAbs ∧ x.q.natAbs ≤ 100000000
  widthOk : 0 < width.toNat ∧ width.toNat ≤ 1000000000000000

variable {s : SvmState} {m width q : Ptr} {x : Venue.Tick.Member}

theorem decode (q : Ptr) : (short q ↔ lots q < 0) ∧ (amount q).toNat = (lots q).natAbs := by
  have cap := q.toNat_lt
  simp only [amount,short,lots,ge_iff_le,UInt64.le_iff_toNat_le,
    show (0x8000000000000000:Ptr).toNat = 2^63 by rfl]
  split <;> split <;> first | omega | simp only [UInt64.toNat_sub,UInt64.toNat_zero];omega

theorem location (x : Venue.Tick.Member) (width : Ptr) :
    Venue.Tick.atTick x width.toNat =
      ⟨if x.q < 0 then 1 else 0,index x width / 64,(index x width % 64).toNat⟩ := by
  simp only [Venue.Tick.atTick,index,scale,Int.natCast_mul]
  rfl

theorem limits (h : Linked s m width x) : 1 < scale x width ∧ scale x width < 2^126 := by
  have cap := Nat.mul_le_mul h.live.2 h.widthOk.2
  have pos := Nat.mul_pos h.live.1 h.widthOk.1
  unfold scale;omega

theorem numerator (h : Linked s m width x) :
    (if decide (short (s.readU64 (m+27))) != decide (2^127 ≤ value s (m+43))
      then -(x.weight.natAbs : Int) else x.weight.natAbs) = x.weight*x.q.sign := by
  have mag := size s (m+43)
  have weight := h.weight
  unfold FundSigned.signed at weight
  have live := h.live.1
  simp only [(decode _).1,h.quantity]
  by_cases neg : x.q < 0
  · rw [Int.sign_eq_neg_one_of_neg neg,Int.mul_neg_one]
    simp only [decide_eq_true neg,bne_iff_ne,ne_eq,eq_comm (a := true),decide_eq_true_eq]
    split <;> split at weight <;> omega
  · rw [Int.sign_eq_one_of_pos (show 0 < x.q by omega),Int.mul_one]
    simp only [decide_eq_false neg,bne_iff_ne,ne_eq,eq_comm (a := false),decide_eq_false_iff_not]
    split <;> split at weight <;> omega

theorem bounded (h : Linked s m width x) : -(2^127) ≤ index x width ∧ index x width < 2^127 := by
  have cap := size s (m+43)
  have weight := h.weight
  unfold FundSigned.signed at weight
  have bound : x.weight.natAbs ≤ 2^127 := by split at weight <;> omega
  have den := (limits h).1
  have pos : 0 < (scale x width : Int) := by omega
  rw [index,Int.le_ediv_iff_mul_le pos,Int.ediv_lt_iff_lt_mul pos,← numerator h]
  split <;> omega

end Program.TickIndex
