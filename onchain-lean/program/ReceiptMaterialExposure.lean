import ReceiptMaterialData
import ReceiptFinalResume
import AdlPermitGuard

namespace Program.ReceiptMaterialExposure
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open ReceiptMaterialRule
variable {s t u v : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open ReceiptMaterialWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open ReceiptMaterialData (Data Width)
open ReceiptFinalWords (Pair)
open ReceiptFinalFields (Field piece readFour)
open ReceiptFinalHistorical
open ReceiptFinalMath
open ReceiptFinalInterval (byQty)
open SweepFeesEligible (load readByte requireStep)
open CollectSequence (bind)
open LaneEndSigns (wordNat)
open WideDivide (pack)
variable {x y z : Pair}

def quantity (s : SvmState) (q : Slots) :=
  Pair.signed (s.readU64 (dataPtr q.ip+57))

def balancePair (s : SvmState) (q : Slots) :=
  (Pair.units (s.readU64 (dataPtr q.ip+45))).add (Pair.small (s.readU64 (dataPtr q.ip+149)))

def weightPair (s : SvmState) (q : Slots) :=
  let a := (piece s (dataPtr q.ip) 65).sub (balancePair s q)
  let t := a.sub (piece s (dataPtr q.ip) 97)
  (t.sub (piece s (dataPtr q.ip) 113)).sub (piece s (dataPtr q.ip) 81)

def marked (s : SvmState) (q : Slots) :=
  (byQty (ReceiptFinalBreach.markPair s (dataPtr q.r)) (quantity s q)).sub (weightPair s q)

structure Limits (b : Bundle) : Prop where
  lots : (ReceiptMaterialRule.lots b).natAbs ≤ 100000000
  funds : funded b ≤ 10^27
  cost : (ReceiptMaterialRule.cost b).natAbs ≤ 7*10^32

theorem limits (ok : valid b) : Limits b := by
  obtain ⟨⟨a,c,d,e⟩,sz⟩ := LaneCashFields.priorBound ok.1
  have fund : funded b ≤ 10^27 := ((TickMemberFunds.exact ..).mp ok.2).2
  exact ⟨sz,fund,by unfold cost;omega⟩

theorem lotsRead (im : Data s q msg b) (w : Width b) :
    (quantity s q).lo.toNat = atoms b.ip 57 :=
  read64 im.ip.bytes 57 (by have := w.ip;omega)

theorem lotsSigned (im : Data s q msg b) (w : Width b) :
    num (quantity s q) = lots b := by
  have eq : (s.readU64 (dataPtr q.ip+57)).toNat = atoms b.ip 57 := lotsRead im w
  rw [quantity,ReceiptFinalProduct.boundSign,eq]
  rfl

theorem fundsRead (im : Data s q msg b) (w : Width b) :
    val (balancePair s q) = funded b := by
  have a : s.readU64 (dataPtr q.ip+45) = word b.ip.raw 45 :=
    OwnerRead.wordAt im.ip.bytes 45 (by have := w.ip;omega)
  have c : s.readU64 (dataPtr q.ip+149) = word b.ip.raw 149 :=
    OwnerRead.wordAt im.ip.bytes 149 (by have := w.ip;omega)
  have := (word b.ip.raw 45).toNat_lt
  have := (word b.ip.raw 149).toNat_lt
  rw [balancePair,sum,units,small,a,c,Nat.mod_eq_of_lt (by omega)]
  rfl

theorem combine {a c d e f : Pair}
    (ha : (num a).natAbs ≤ 10^32) (hf : (num f).natAbs ≤ 10^27)
    (hc : (num c).natAbs ≤ 2*10^32) (hd : (num d).natAbs ≤ 2*10^32)
    (he : (num e).natAbs ≤ 10^32) :
    num ((((a.sub f).sub c).sub d).sub e) = num a - num f - num c - num d - num e := by
  have first := subtracts (x:=a) (y:=f) (by omega)
  have second := subtracts (x:=a.sub f) (y:=c) (by rw [first];omega)
  have third := subtracts (x:=(a.sub f).sub c) (y:=d) (by rw [second,first];omega)
  rw [subtracts (by rw [third,second,first];omega),third,second,first]

theorem costRead (im : Data s q msg b) (w : Width b) (ok : valid b) :
    num (weightPair s q) = cost b := by
  have h : Field s (dataPtr q.ip) b.ip 157 := ⟨im.ip.bytes,w.ip⟩
  have n65 : num (piece s (dataPtr q.ip) 65) = (Release.leg b.ip.raw).basis := h.signedVal 65
  have n97 : num (piece s (dataPtr q.ip) 97) = (Release.leg b.ip.raw).trading := h.signedVal 97
  have n113 : num (piece s (dataPtr q.ip) 113) = (Release.leg b.ip.raw).funding := h.signedVal 113
  have n81 : num (piece s (dataPtr q.ip) 81) = (Release.leg b.ip.raw).checkpoint := h.signedVal 81
  obtain ⟨a,c,d,e⟩ := (LaneCashFields.priorBound ok.1).1
  have fund := (limits ok).funds
  have n : num (balancePair s q) = funded b := by
    rw [ReceiptFinalMath.nat _ (by rw [fundsRead im w];omega),fundsRead im w]
  rw [weightPair,combine (by rw [n65];exact a) (by rw [n,Int.natAbs_natCast];exact fund)
    (by rw [n97];exact c) (by rw [n113];exact d) (by rw [n81];exact e),n65,n,n97,n113,n81]

theorem magnitude (ok : valid b) (yes : active b.r b.g) :
    (value b).natAbs ≤ 8*10^32 := by
  have hi := ReceiptFinalQuantity.product (limits ok).lots (ReceiptFinalBreach.range yes.1.1)
  have := (limits ok).cost
  unfold value
  omega

theorem markedRead (im : Data s q msg b) (w : Width b) (ok : valid b)
    (yes : active b.r b.g) : num (marked s q) = value b := by
  have h : Field s (dataPtr q.r) b.r 370 := ⟨im.r.bytes,w.r⟩
  have qval := lotsSigned im w
  have mark := ReceiptFinalBreach.markValue h yes.1.1
  have limit := magnitude ok yes
  have update := ReceiptFinalQuantity.applied (x:=ReceiptFinalBreach.markPair s (dataPtr q.r))
    (y:=quantity s q) (by rw [mark];exact Nat.le_trans (ReceiptFinalBreach.range yes.1.1) (by decide))
      (by rw [qval];exact (limits ok).lots)
  rw [qval,mark] at update
  have costEq := costRead im w ok
  rw [marked,subtracts (by rw [update,costEq];exact Nat.lt_of_le_of_lt limit (by decide)),update,costEq]

end Program.ReceiptMaterialExposure
