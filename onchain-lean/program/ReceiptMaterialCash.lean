import ReceiptMaterialProgress
import ReceiptMaterialResidual
import FlatDefaultLimits

namespace Program.ReceiptMaterialCash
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

open FlatDefaultLimits (sequence)
open FlatDefaultRule (advances)

def amountWord (b : Bundle) := UInt64.ofNat (whole b)
def dustWord (b : Bundle) := UInt64.ofNat (dust b)

theorem wholeLimit (ok : allowed b) (ret : retained b) :
    whole b ≤ cap ∧ dust b < scale ∧ whole b * scale + dust b = prior b + credit b := by
  have c := ok.1.1.2.2.2.1.2.2.1
  have yes := ok.2.2.2.1
  have small : prior b < scale := by
    unfold prior;split
    · exact (ret ‹_›).1
    · decide
  unfold whole dust
  unfold scale cap at *
  omega

theorem wholeNat (ok : allowed b) (ret : retained b) :
    (amountWord b).toNat = whole b := by
  rw [amountWord,UInt64.toNat_ofNat',Nat.mod_eq_of_lt
    (Nat.lt_of_le_of_lt (wholeLimit ok ret).1 (by decide : cap < 2^64))]

theorem dustNat (ok : allowed b) (ret : retained b) :
    (dustWord b).toNat = dust b := by
  rw [dustWord,UInt64.toNat_ofNat',Nat.mod_eq_of_lt
    (Nat.lt_trans (wholeLimit ok ret).2.1 (by decide : scale < 2^64))]

theorem amountOf (x : Pair) (old : Ptr) (ok : allowed b) (ret : retained b)
    (paid : val x = credit b) (priorEq : old.toNat = prior b) :
    ReceiptFinalPlan.refund x old = amountWord b ∧
    ReceiptFinalPlan.carry x old = dustWord b := by
  have c := ok.1.1.2.2.2.1.2.2.1
  have yes := ok.2.2.2.1
  have small : prior b < scale := by
    unfold prior; split
    · exact (ret ‹_›).1
    · decide
  have le := Nat.le_trans (Nat.le_add_left _ _) (Nat.le_trans yes c)
  obtain ⟨u,v⟩ := ReceiptFinalMath.division (x:=x) (by rw [paid];exact le)
  simp only [←UInt64.toNat_inj,wholeNat ok ret,dustNat ok ret,ReceiptFinalPlan.refund,ReceiptFinalPlan.carry,
    UInt64.toNat_add,UInt64.toNat_div,UInt64.toNat_mod,
    show FlatDefaultPlan.scale.toNat = scale by rfl,u,v,paid,priorEq,whole,dust]
  unfold scale cap at *
  omega

theorem priorFit (x : Pair) : (x.hi = 0 ∧ x.lo < 1000000000000) ↔ val x < scale := by
  rw [← UInt64.toNat_inj,UInt64.toNat_zero,UInt64.lt_iff_toNat_lt,
    show (1000000000000:Ptr).toNat = scale by rfl]
  unfold val WideValue.join scale
  omega

theorem recovered (im : Data s q msg b) (yes : tail rt b) {k : Ptr} :
    ReceiptMaterialPlan.prior (dataPtr q.res) q.count s = .ok k t ↔
      retained b ∧ k.toNat = prior b ∧ t = s := by
  have cnt := ReceiptMaterialInput.nine im.count
  simp only [ReceiptMaterialPlan.prior,beq_iff_eq,cnt,retained,prior]
  by_cases ex : b.extra = true
  · have size : b.res.raw.data.length = 100 := by
      unfold tail at yes
      split at yes
      · exact yes.2.2.2.2.1.2.1
      · simp [ex] at yes
    have h : Field s (dataPtr q.res) b.res 100 := ⟨(im.res ex).bytes,Nat.le_of_eq size.symm⟩
    have eq : val (piece s (dataPtr q.res) 76) = amount b.res 76 := h.value 76
    have seq : (s.readU64 (dataPtr q.res+92)).toNat = Wire.read b.res.raw.data 92 8 := h.eight 92
    simp only [ex,ite_true,true_implies,ReceiptFinalFields.read,requireStep,load,sequence,seq,
      Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,priorFit,eq,Pure.pure,SolanaM.pure,
      SvmStep.ok.injEq,advances,and_assoc]
    apply and_congr_right
    intro small
    have word := (ReceiptFinalFields.loVal (x:=piece s (dataPtr q.res) 76)
      (by rw [eq];exact Nat.lt_trans small (by decide : scale < 2^64))).2
    rw [← UInt64.toNat_inj,word,eq,eq_comm (a:=amount b.res 76),eq_comm (a:=s)]
  · simp [ex,Pure.pure,SolanaM.pure,←UInt64.toNat_inj,eq_comm]

theorem received (im : Data s q msg b) (yes : tail rt b) (ret : retained b) :
    ReceiptMaterialPlan.prior (dataPtr q.res) q.count s = .ok (UInt64.ofNat (prior b)) s := by
  apply (recovered im yes).mpr
  have small : prior b < scale := by
    unfold prior;split
    · exact (ret ‹_›).1
    · decide
  exact ⟨ret,by rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt
    (Nat.lt_trans small (by decide : scale < 2^64))],rfl⟩

end Program.ReceiptMaterialCash
