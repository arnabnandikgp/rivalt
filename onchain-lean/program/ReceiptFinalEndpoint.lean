import ReceiptFinalSnapshot
import ReceiptFinalProduct

namespace Program.ReceiptFinalEndpoint
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open ReceiptFinalWords (Pair)
open ReceiptFinalMath
open ReceiptFinalHistorical
open ReceiptFinalFields
open SweepFeesEligible (load readByte requireStep)
open FlatDefaultEligibility (readHalf)
open CollectSequence (bind)
variable {r g : Row} {s t u : SvmState} {p z : Ptr} {x y : Pair}

open ReceiptFinalProduct

def coordinate (s : SvmState) (p : Ptr) :=
  ((Pair.signed (s.readU64 (p+81))).times 64).add (Pair.small (s.mem (p+89)).toUInt64)

def bottom (s : SvmState) (p : Ptr) :=
  (product (coordinate s p).abs (piece s p 138)).choose (coordinate s p).negative

theorem coordinateVal (h : Field s p r 370) : num (coordinate s p) = tick r := by
  have w81 : (s.readU64 (p+81)).toNat = atoms r 81 := h.eight 81
  have u89 : s.mem (p+89) = byte r.raw 89 := h.one 89
  rw [coordinate,tickValue,UInt8.toNat_toUInt64,u89,tick,page,boundSign,w81]
  rfl

theorem magnitude (r : Row) :
    (lower r).natAbs = (tick r).natAbs * amount r 138 := by
  rw [lower,Int.natAbs_mul,ReceiptFinalHistorical.width,Int.natAbs_natCast]

theorem decoded (h : Field s p r 370) (fit : endpoints r) : num (bottom s p) = lower r := by
  have v138 : val (piece s p 138) = amount r 138 := h.value 138
  have le := fit.2.2
  rw [magnitude] at le
  rw [bottom,signProduct (by rw [coordinateVal h,v138];exact le),coordinateVal h,v138]

theorem checked (h : Field s p r 370) :
    ReceiptFinalInterval.lower p s = .ok x t ↔
      endpoints r ∧ bottom s p = x ∧ t = s := by
  have v138 : val (piece s p 138) = amount r 138 := h.value 138
  simp only [ReceiptFinalInterval.lower,load,readByte,ReceiptFinalFields.read,requireStep,
    Pure.pure,SolanaM.pure,SvmStep.ok.injEq]
  have checks (a b : Pair) (ok : Prop) :
      (((a.hi == 0 || b.hi == 0) && (long a b).fits (short a b)) = true ∧
        (!Pair.tickCap.lt (product a b)) = true ∧ ok) ↔
        val a * val b ≤ 10^30 ∧ ok := and_assoc.symm.trans (and_congr_left' check)
  rw [show ((Pair.signed (s.readU64 (p+81))).times 64).add
    (Pair.small (s.mem (p+89)).toUInt64) = coordinate s p by rfl]
  apply (and_congr_right' (checks (coordinate s p).abs (piece s p 138) (bottom s p = x ∧ s = t))).trans
  rw [ReceiptFinalMath.abs,coordinateVal h,
    Bool.and_eq_true,notZero,notLess,ReceiptFinalSnapshot.price,v138]
  simp only [endpoints,ReceiptFinalHistorical.width,maxPrice,magnitude,and_assoc]
  rw [eq_comm (a:=s) (b:=t)]
  have same : (0 < amount r 138 ∧ amount r 138 ≤ 10^21) ↔
      (0 < (amount r 138:Int) ∧ (amount r 138:Int) ≤ 10^21) := by omega
  simp only [←and_assoc]
  rw [same]

theorem before {α : Type} {k : Pair → SolanaM α} {a : α} (h : Field s p r 370) :
    (ReceiptFinalInterval.lower p >>= k) s = .ok a t ↔
    endpoints r ∧ k (bottom s p) s = .ok a t := by
  simp only [bind_ok_iff,checked h]
  constructor
  · rintro ⟨_,_,⟨ok,rfl,rfl⟩,c⟩
    exact ⟨ok,c⟩
  · rintro ⟨ok,c⟩
    exact ⟨_,_,⟨ok,rfl,rfl⟩,c⟩

end Program.ReceiptFinalEndpoint
