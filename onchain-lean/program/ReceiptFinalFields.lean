import ReceiptFinalMath
import ReceiptFinalHistorical
import FlatDefaultEligibility

namespace Program.ReceiptFinalFields
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open ReceiptFinalWords (Pair)
open ReceiptFinalMath
open ReceiptFinalHistorical
open SweepFeesEligible (load readByte requireStep)
open FlatDefaultEligibility (readHalf)
open CollectSequence (bind)
variable {r g : Row} {s t u : SvmState} {p z : Ptr} {x y : Pair}

variable {w : Nat}
structure Field (s : SvmState) (p : Ptr) (r : Row) (w : Nat) : Prop where
  im : BytesAt s p r.raw.data
  room : w ≤ r.raw.data.length

def piece (s : SvmState) (p i : Ptr) : Pair :=
  ⟨s.readU64 (p+i),s.readU64 (p+(i+8))⟩

theorem read {α : Type} (s : SvmState) (p i : Ptr) (k : Pair → SolanaM α) :
    (Pair.load p i >>= k) s = k (piece s p i) s := rfl

theorem readFour {α : Type} (s : SvmState) (p i : Ptr) (k : UInt32 → SolanaM α) :
    (loadU32 p i >>= k) s = k (s.readU32 (p+i)) s := rfl

namespace Field
variable (h : Field s p r w)
include h
theorem value (i : Nat) (fit : i+16 ≤ w := by decide) :
    val (piece s p (UInt64.ofNat i)) = amount r i := by
  simp only [piece,val]
  rw [show (8:Ptr) = UInt64.ofNat 8 by rfl,← UInt64.ofNat_add,OwnerRead.wordAt h.im i (by have := h.room;omega),
    OwnerRead.wordAt h.im (i+8) (by have := h.room;omega)]
  exact FlatDefaultDebt.wide (a:=r.raw) h.im i (by have := h.room;omega)

theorem signedVal (i : Nat) (fit : i+16 ≤ w := by decide) :
    num (piece s p (UInt64.ofNat i)) = signed r i := by
  rw [num,h.value i fit]
  simp only [FundSigned.signed,signed,amount,RiskWire.signed]
  split <;> split <;> omega

theorem one (i : Nat) (fit : i+1 ≤ w := by decide) :
    s.mem (p+UInt64.ofNat i) = byte r.raw i :=
  AccountImage.asByte h.im i (by have := h.room;omega)

theorem two (i : Nat) (fit : i+2 ≤ w := by decide) :
    (s.readU16 (p+UInt64.ofNat i)).toNat = Wire.read r.raw.data i 2 :=
  OwnerRead.read16 h.im i (by have := h.room;omega)

theorem four (i : Nat) (fit : i+4 ≤ w := by decide) :
    (s.readU32 (p+UInt64.ofNat i)).toNat = Wire.read r.raw.data i 4 :=
  read32 h.im i (by have := h.room;omega)

theorem eight (i : Nat) (fit : i+8 ≤ w := by decide) :
    (s.readU64 (p+UInt64.ofNat i)).toNat = atoms r i :=
  read64 h.im i (by have := h.room;omega)
end Field

theorem select (x y : Pair) (b : Bool) :
    Pair.select b x y = if b then x else y := by cases b <;> rfl

theorem loVal (small : val x < 2^64) :
    x.hi = 0 ∧ x.lo.toNat = val x := by
  rw [← UInt64.toNat_inj,UInt64.toNat_zero]
  unfold val WideValue.join at *
  omega

theorem splitHi (bound : val x < 2^64) : x.hi = 0 := (loVal bound).1

theorem nonnegative : (!x.negative) = true ↔ 0 ≤ num x := by
  rw [Bool.not_eq_true',← Bool.not_eq_true,negative,Int.not_lt]

theorem notZero : (!x.zero) = true ↔ 0 < val x := by
  rw [Bool.not_eq_true',← Bool.not_eq_true,zero]
  omega

theorem validFit {n : Ptr} :
    x.fits n = true ↔ val x * n.toNat < 2^128 := by
  have lo := WideProof.product x.lo n
  have hi := WideProof.product x.hi n
  have a := (x.lo*n).toNat_lt
  have b := (x.hi*n).toNat_lt
  have fit : (x.hi*n).toNat ≤ (0xffffffffffffffff:Ptr).toNat := by
    change _ ≤ 18446744073709551615
    omega
  simp only [Pair.fits,Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,← UInt64.toNat_inj,
    UInt64.toNat_zero,UInt64.le_iff_toNat_le,SweepFeesMath.minus fit,
    show (0xffffffffffffffff:Ptr).toNat = 18446744073709551615 by rfl,
    val,WideValue.join,Nat.add_mul,Nat.mul_assoc]
  omega

end Program.ReceiptFinalFields
