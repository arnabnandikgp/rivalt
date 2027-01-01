import ReceiptMaterialCash

namespace Program.ReceiptMaterialAdmit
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
open ReceiptMaterialExposure
open ReceiptMaterialCash (amountWord dustWord wholeNat dustNat wholeLimit)
open FlatDefaultLimits (sequence)
open FlatDefaultRule (advances)
open SweepFeesMath (plus minus)

def guardCash (q : Slots) (b : Bundle) : SolanaM Unit := do
  if q.count == 9 then
    SolanaM.require (amountWord b <= Cash.cap &&
      (← loadU64 (dataPtr q.ma) 83) <= Cash.cap-amountWord b) 6010

def checkBook (q : Slots) (b : Bundle) : SolanaM Unit := do
  let _ ← SweepFees.total (dataPtr q.l)
  SolanaM.require (amountWord b <= (← loadU64 (dataPtr q.l) 60)) 6013
  SolanaM.require ((← loadU64 (dataPtr q.ma) 101) != 0xffffffffffffffff &&
    (← loadU64 (dataPtr q.ip) 129) != 0xffffffffffffffff &&
    (← loadU64 (dataPtr q.ex) 108) != 0xffffffffffffffff &&
    (← loadU64 (dataPtr q.ex) 116) != 0xffffffffffffffff &&
    (← loadU64 (dataPtr q.l) 68) != 0xffffffffffffffff &&
    (← loadU64 (dataPtr q.g) 95) != 0xffffffffffffffff) 6010

def admit (q : Slots) (b : Bundle) :=
  ReceiptMaterialPlan.admit (dataPtr q.ma) (dataPtr q.ip) (dataPtr q.ex) (dataPtr q.l)
    (dataPtr q.g) q.count (amountWord b)

theorem split (q : Slots) (b : Bundle) :
    admit q b = (do guardCash q b;checkBook q b : SolanaM Unit) := by
  cases h : q.count == 9 <;>
    simp only [admit,ReceiptMaterialPlan.admit,checkBook,guardCash,h,Bool.false_eq_true,ite_true,ite_false,GovernRole.assoc,
      CreateInvoke.pureBind]

theorem enough (im : Data s q msg b) (w : Width b) (a : allowed b) (c : retained b) :
    guardCash q b s = .ok () t ↔ (b.extra = true → atoms b.ma 83 + whole b ≤ cap) ∧ t = s := by
  have count := ReceiptMaterialInput.nine im.count
  have bal : (s.readU64 (dataPtr q.ma+83)).toNat = atoms b.ma 83 :=
    read64 im.ma.bytes 83 (by have := w.ma;omega)
  simp only [guardCash,beq_iff_eq,count]
  by_cases extra : b.extra = true
  · rw [ite_eq_left extra,load,require_ok_iff,Bool.and_eq_true,
      decide_eq_true_eq,decide_eq_true_eq,SweepFeesEligible.headroom,wholeNat a c,bal,Nat.add_comm]
    simp only [extra,true_implies,SweepFeesRule.cap,cap]
  · simp [extra,Pure.pure,SolanaM.pure,eq_comm]

abbrev book (b : Bundle) := allocated b ≤ cap ∧ whole b ≤ atoms b.l 60 ∧
  advances b.ma 101 ∧ advances b.ip 129 ∧ advances b.ex 108 ∧ advances b.ex 116 ∧
  advances b.l 68 ∧ advances b.g 95

theorem totalStep {k : Ptr → SolanaM Unit} (im : Data s q msg b) (w : Width b) :
    (SweepFees.total (dataPtr q.l) >>= k) s = .ok () t ↔ allocated b ≤ cap ∧
      k (SweepFeesMath.pooled b.cash.cash.cash) s = .ok () t := by
  have step : SweepFees.total (dataPtr q.l) s =
      if allocated b ≤ cap then .ok (SweepFeesMath.pooled b.cash.cash.cash) s else .err 6013 s :=
    SweepFeesMath.total (b:=b.cash.cash.cash) im.l.bytes w.l
  simp only [Bind.bind,SolanaM.bind,step]
  by_cases fit : allocated b ≤ cap
  · simp only [fit,ite_true,true_and]
  · simp [fit]

theorem sufficient (im : Data s q msg b) (w : Width b) (a : allowed b) (c : retained b) :
    checkBook q b s = .ok () t ↔ book b ∧ t = s := by
  have a101 : (s.readU64 (dataPtr q.ma+101)).toNat = Wire.read b.ma.raw.data 101 8 :=
    read64 im.ma.bytes 101 (by have := w.ma;omega)
  have a129 : (s.readU64 (dataPtr q.ip+129)).toNat = Wire.read b.ip.raw.data 129 8 :=
    read64 im.ip.bytes 129 (by have := w.ip;omega)
  have a108 : (s.readU64 (dataPtr q.ex+108)).toNat = Wire.read b.ex.raw.data 108 8 :=
    read64 im.ex.bytes 108 (by have := w.ex;omega)
  have a116 : (s.readU64 (dataPtr q.ex+116)).toNat = Wire.read b.ex.raw.data 116 8 :=
    read64 im.ex.bytes 116 (by have := w.ex;omega)
  have a60 : (s.readU64 (dataPtr q.l+60)).toNat = Wire.read b.l.raw.data 60 8 :=
    read64 im.l.bytes 60 (by have := w.l;omega)
  have a68 : (s.readU64 (dataPtr q.l+68)).toNat = Wire.read b.l.raw.data 68 8 :=
    read64 im.l.bytes 68 (by have := w.l;omega)
  have a95 : (s.readU64 (dataPtr q.g+95)).toNat = Wire.read b.g.raw.data 95 8 :=
    read64 im.g.bytes 95 (by have := w.g;omega)
  rw [checkBook,totalStep im w]
  simp only [load,requireStep,require_ok_iff,Bool.and_eq_true,sequence,decide_eq_true_eq,
    UInt64.le_iff_toNat_le,a101,a129,a108,a116,a60,a68,a95,wholeNat a c,book,
    allocated,atoms,advances,and_assoc]

theorem checked (im : Data s q msg b) (w : Width b) (a : allowed b) (c : retained b) :
    admit q b s = .ok () t ↔ released b ∧ t = s := by
  simp only [split,bind_ok_iff,OwnerContext.one,enough im w a c]
  constructor
  · rintro ⟨_,⟨h,rfl⟩,yes⟩
    obtain ⟨d,rfl⟩ := (sufficient im w a c).mp yes
    exact ⟨⟨h,d⟩,rfl⟩
  · rintro ⟨⟨h,d⟩,rfl⟩
    exact ⟨_,⟨h,rfl⟩,(sufficient im w a c).mpr ⟨d,rfl⟩⟩

end Program.ReceiptMaterialAdmit
