import ReceiptFinalReserve
import ReceiptFinalData
import ReceiptFinalFields

namespace Program.ReceiptFinalReconcile
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open ReceiptFinalRule
variable {s t u v : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open ReceiptFinalWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open ReceiptFinalWords (Pair)
open ReceiptFinalMath
open ReceiptFinalHistorical
open ReceiptFinalFields (Field piece readFour)
open SweepFeesEligible (load requireStep)
open ReceiptFinalData (Data Width)

theorem small (x : Pair) :
    ((!x.negative) = true ∧ (x.hi = 0 ∧ x.lo < FlatDefaultPlan.scale)) ↔ val x < scale := by
  rw [Bool.not_eq_true',← Bool.not_eq_true,negSign,← UInt64.toNat_inj,UInt64.toNat_zero,
    UInt64.lt_iff_toNat_lt,show FlatDefaultPlan.scale.toNat = scale by rfl]
  unfold val WideValue.join scale
  omega

def owed (s : SvmState) (q : Slots) :=
  (Pair.units (s.readU64 (dataPtr q.r+298))).sub (piece s (dataPtr q.g) 78)

theorem owedVal (im : Data s q msg b) (w : Width b) (a : active b.r b.g) :
    val (owed s q) = due b.r b.g := by
  have h : Field s (dataPtr q.r) b.r 370 := ⟨im.r.bytes,w.r⟩
  have k : Field s (dataPtr q.g) b.g 103 := ⟨im.g.bytes,w.g⟩
  have n : (s.readU64 (dataPtr q.r+298)).toNat = draw b.r := h.eight 298
  have d : val (piece s (dataPtr q.g) 78) = debt b.g := k.value 78
  have draw := a.1.2.2.2.2.2.2.1
  have yes := a.2.2.1
  unfold scale at draw
  rw [owed,subNat (by rw [units,n,d];omega),units,n,d]

theorem checked (im : Data s q msg b) (w : Width b) (a : active b.r b.g) :
    ReceiptFinalPlan.reconciled (dataPtr q.r) (dataPtr q.g) (dataPtr q.j) s = .ok () t ↔
    eligible b ∧ t = s := by
  have h : Field s (dataPtr q.r) b.r 370 := ⟨im.r.bytes,w.r⟩
  have k : Field s (dataPtr q.g) b.g 103 := ⟨im.g.bytes,w.g⟩
  have j : Field s (dataPtr q.j) b.j 204 := ⟨im.j.bytes,w.j⟩
  have m : (s.readU32 (dataPtr q.g+42)).toNat = remaining b.g := k.four 42
  have e : val (piece s (dataPtr q.r) 322) = earmarked b.r := h.value 322
  have p : val (piece s (dataPtr q.j) 132) = prior b := j.value 132
  rw [ReceiptFinalPlan.reconciled,ReceiptFinalFields.read,requireStep,readFour,requireStep,
      Bool.and_eq_true,Bool.and_eq_true,beq_iff_eq,beq_iff_eq,decide_eq_true_eq,
      ←UInt32.toNat_inj,UInt32.toNat_zero,m,and_assoc (b:=remaining b.g = 0),
      ←and_assoc (a:=(!Pair.negative _) = true),small,p]
  rw [eligible,and_iff_right a]
  simp only [and_assoc]
  apply and_congr_right
  intro _
  apply and_congr_right
  intro _
  rw [load,ReceiptFinalFields.read,ReceiptFinalFields.read,require_ok_iff,notLess,e,
    ←owedVal im w a]
  rfl

end Program.ReceiptFinalReconcile
