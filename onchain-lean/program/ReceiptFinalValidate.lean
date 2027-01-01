import ReceiptFinalLimits

namespace Program.ReceiptFinalValidate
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

open ReceiptFinalQuantity
open ReceiptFinalLimits (rangeTest single boundChecked reserveChecked)

theorem reduced (a : Before s p r) :
    ReceiptFinalInterval.validate p s = .ok () t ↔
    interval r ∧ (current s p).same (piece s p 338) = true ∧
    claims r ≤ cap*scale ∧ deficit r ≤ cap*scale ∧
    rangeTest (floor s p) (ceiling s p) (current s p) (piece s p 306) (piece s p 354) ∧
    (piece s p 322).same (Pair.select (single (floor s p) (ceiling s p))
      ((Pair.units (s.readU64 (p+298))).sub (piece s p 354)) (Pair.units (s.readU64 (p+298)))) = true ∧
    t = s := by
  have c : val (piece s p 306) = claims r := a.field.value 306
  have d : val (piece s p 354) = deficit r := a.field.value 354
  simp only [ReceiptFinalInterval.validate,ReceiptFinalEndpoint.before a.field,
    and_iff_right a.endpoints,ReceiptFinalFields.read,requireStep,Bool.and_eq_true,capped,c,d]
  refine (and_congr a.intervalChecked (and_congr Iff.rfl ?_))
  rw [and_assoc]
  apply and_congr_right
  intro _
  apply and_congr_right
  intro _
  simp only [rangeTest,single,floor,ceiling,current,lo,hi,refValue,
    ReceiptFinalBreach.markPair,ReceiptFinalBreach.ceilPair]
  split
  · rename_i yes
    simp only [yes,ite_true]
    simp only [requireStep,load,ReceiptFinalFields.read,require_ok_iff,Bool.and_eq_true]
  rename_i no
  simp only [no,Bool.false_eq_true,ite_false]
  split
  · rename_i yes
    simp only [yes,ite_true]
    simp only [requireStep,load,ReceiptFinalFields.read,require_ok_iff,Bool.and_eq_true]
  · rename_i no
    simp only [no,Bool.false_eq_true,ite_false]
    simp only [requireStep,load,ReceiptFinalFields.read,require_ok_iff,and_assoc]

theorem smaller (a : Before s p r) (h : ReceiptFinalInterval.validate p s = .ok () t) :
    deficit r ≤ cap*scale ∧ t = s := by
  obtain ⟨_,_,_,le,_,_,done⟩ := (reduced a).mp h
  exact ⟨le,done⟩

theorem checked (a : Before s p r) (funded : deficit r ≤ draw r*scale) :
    ReceiptFinalInterval.validate p s = .ok () t ↔ amounts r ∧ t = s := by
  have h := a.field
  have n338 : num (piece s p 338) = signed r 338 := h.signedVal 338
  have v306 : val (piece s p 306) = amount r 306 := h.value 306
  have v354 : val (piece s p 354) = amount r 354 := h.value 354
  have v322 : val (piece s p 322) = amount r 322 := h.value 322
  have w298 : (s.readU64 (p+298)).toNat = atoms r 298 := h.eight 298
  obtain ⟨lo,hi⟩ := a.extrema
  rw [reduced a,amounts]
  rw [and_assoc,and_assoc (a:=equity r = _),and_assoc (a:=claims r ≤ _),
    and_assoc (a:=deficit r ≤ _),and_assoc (a:=ReceiptFinalHistorical.bounds r)]
  apply and_congr_right
  intro valid
  rw [ReceiptFinalMath.eq,a.currentVal valid,n338,eq_comm (a:=qty r*mark r - weight r)]
  apply and_congr_right
  intro eq
  apply and_congr_right
  intro c
  apply and_congr_right
  intro d
  rw [boundChecked (ReceiptFinalLimits.ranges a valid eq) lo hi ((a.currentVal valid).trans eq.symm)
    v306 v354 c d,reserveChecked lo hi v354 v322 w298 funded]

end Program.ReceiptFinalValidate
