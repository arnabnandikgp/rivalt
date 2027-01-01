import SweepFeesFunds
import CashBump
import OwnerDual

namespace Program.SweepFeesWrite
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open SweepFeesRule
variable {s t u v w : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open SweepFeesWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open SweepFeesMath (plus minus before able)
open LaneEndSigns (wordNat)
open SweepFeesClassify (Balances widths)
open SweepFeesPair (pair sizeOfPair readPair other transferred transferredLen staged stagedLen
  splitLen stagedSeq transferSeq)
open SweepFeesFold (qty quantity)
open StoreImage (Updated)
open OwnerDual (Both)

variable {a f : Ptr} {i j k : Nat} {base : Bytes}

def wrote (s : SvmState) (p : Ptr) (i : Nat) (x y : Ptr) :=
  (s.writeU64 (p+UInt64.ofNat i) x).writeU64 (p+UInt64.ofNat (i+8)) y

theorem two (im : BytesAt s p base) (space : i+16 ≤ base.length) (x y : Ptr) :
    Updated s (wrote s p i x y) p (pair base i x.toNat y.toNat) := by
  have a := StoreImage.word im i x (by omega)
  have len := length64 base i x (by omega)
  have b := StoreImage.word a.data (i+8) y (by omega)
  exact StoreImage.compose a b (length64 _ _ _ (by omega)).symm

theorem clear {r : Row} (im : BytesAt s (dataPtr p) r.raw.data) (wide : r.raw.data.length = 59) :
    ∃ t, SweepFees.clear p s = .ok () t ∧ Updated s t (dataPtr p) (zero r).raw.data ∧
      t.stackSp = s.stackSp ∧ (zero r).raw.data.length = 59 :=
  ⟨wrote s (dataPtr p) 43 0 0,rfl,two im (i:=43) (by omega) 0 0,rfl,
    (sizeOfPair (i:=43) (base:=r.raw.data) (by omega) 0 0).trans wide⟩

def bump (p : Ptr) (i : Nat) := Owner.bump p (UInt64.ofNat i)
def bumpOut (s : SvmState) (p : Ptr) (i j : Nat) := s.writeU64 (p+UInt64.ofNat i) (UInt64.ofNat (j+1))

theorem advance (im : BytesAt s p base) (fit : i+8 ≤ base.length)
    (eq : Wire.read base i 8 = j) :
    bump p i s = if j+1 < 2^64 then .ok () (bumpOut s p i j) else .err 6010 s := by
  have actual := OwnerImage.read64 im i fit
  rw [eq] at actual
  let x := s.readU64 (p+UInt64.ofNat i)
  have same : x < Custody.largest ↔ j+1 < 2^64 := by
    rw [UInt64.lt_iff_toNat_lt,show Custody.largest.toNat = 18446744073709551615 by rfl]
    unfold x;omega
  have inc : x+1 = UInt64.ofNat (j+1) := by rw [←actual,UInt64.ofNat_add,UInt64.ofNat_toNat];rfl
  rw [bump,OwnerProof.bumpStep,Transfer.next]
  by_cases ok : x < Custody.largest
  · rw [ite_eq_left ok,ite_eq_left (same.mp ok),bumpOut,←inc]
  · rw [ite_eq_right ok,ite_eq_right (mt same.mpr ok)]

theorem updated (im : BytesAt s p base) (fit : i+8 ≤ base.length) (lt : j+1 < 2^64) :
    Updated s (bumpOut s p i j) p (put base i (encode 8 (j+1))) := by
  have hit := StoreImage.word im i (UInt64.ofNat (j+1)) fit
  rw [write64,UInt64.toNat_ofNat',Nat.mod_eq_of_lt lt] at hit
  exact hit

def moved (s : SvmState) (a : Ptr) (b : Bundle) := wrote s a 44
  (word b.l.raw 44-qty b) (word b.l.raw 52+qty b-amount b)

def book (s : SvmState) (f : Ptr) (b : Bundle) :=
  let units := qty b+(byte b.f.raw 60).toUInt64
  (wrote s f 44 (word b.f.raw 44+(qty b-units/4)) 0).writeU8 (f+60) (units%4).toUInt8

theorem moveLedger (im : BytesAt s a b.l.raw.data) (wide : 76 ≤ b.l.raw.data.length)
    (ok : accounting b) :
    Updated s (moved s a b) a (transferred b) := by
  have eq := quantity ok
  have amountEq := SweepFeesMath.amountNat ok
  have cap := (SweepFeesMath.fit ok).2.2.1
  unfold posted SweepFeesRule.cap at cap
  have hit := two im (i:=44) (by omega) (word b.l.raw 44-qty b) (word b.l.raw 52+qty b-amount b)
  have plusEq := plus (x:=word b.l.raw 52) (y:=qty b) (by rw [wordNat,eq];omega)
  rw [minus (by rw [eq,wordNat];exact ok.1),
    minus (by rw [amountEq,plusEq,wordNat,eq];exact ok.2.2.2.2.2.1),plusEq,wordNat,wordNat,
    eq,amountEq] at hit
  exact hit

theorem moveLane (im : BytesAt s f b.f.raw.data) (wide : 69 ≤ b.f.raw.data.length)
    (ok : accounting b) : Updated s (book s f b) f (staged b) := by
  have eq := quantity ok
  have split := SweepFeesMath.split eq (by have := SweepFeesMath.fit ok;omega) ok.2.2.1
  let units := qty b+(byte b.f.raw 60).toUInt64
  have hit := two im (i:=44) (by omega) (word b.f.raw 44+(qty b-units/4)) 0
  unfold units at hit
  rw [plus (by rw [wordNat,split.withholding];exact ok.2.2.2.1),wordNat,split.withholding] at hit
  have len := splitLen wide
  have step := StoreImage.byte hit.data 60 (UInt8.ofNat (fraction b)) (by exact Nat.le_trans (by decide : 61 ≤ 69) (by rw [←len] at wide;exact wide))
  rw [book,split.residue]
  exact StoreImage.compose hit step ((overwrite _ _ _ (by change 61 ≤ (SweepFeesPair.split b).length;omega)).1.symm)

end Program.SweepFeesWrite
