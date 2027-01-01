import ReceiptFinalValidate
import ReceiptFinalFunded

namespace Program.ReceiptFinalResume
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

open ReceiptFinalQuantity (Before)
open ReceiptFinalLimits (Ranges limit)
open ReceiptFinalFunded (initial rounds)

theorem inputs (h : Field s p r 370) (a : snapshot r) (b : cell r) (c : breach r) :
    Before s p r := ⟨h,a,b.2.2.2,c.1⟩

theorem ranges (h : Field s p r 370) (c : committed r) : Ranges r :=
  ReceiptFinalLimits.ranges (inputs h c.1 c.2.1 c.2.2.1) c.2.2.2.1.1 c.2.2.2.1.2.1

theorem progress (h : Field s p r 370) (k : Field s z g 103) (ok : committed r) :
    ReceiptFinalInterval.resume p z s = .ok () t ↔ resumed r g ∧ t = s := by
  have f214 : (s.readU32 (p+214)).toNat = Wire.read r.raw.data 214 4 := h.four 214
  have n338 : num (piece s p 338) = signed r 338 := h.signedVal 338
  have v306 : val (piece s p 306) = amount r 306 := h.value 306
  have v354 : val (piece s p 354) = amount r 354 := h.value 354
  have f42 : (s.readU32 (z+42)).toNat = Wire.read g.raw.data 42 4 := k.four 42
  have n46 : num (piece s z 46) = signed g 46 := k.signedVal 46
  have v62 : val (piece s z 62) = amount g 62 := k.value 62
  have v78 : val (piece s z 78) = amount g 78 := k.value 78
  have e := (ranges h ok).equity
  have c := ok.2.2.2.1.2.2.1
  have d := ok.2.2.2.1.2.2.2.1
  simp only [ReceiptFinalInterval.resume,readFour,ReceiptFinalFields.read,requireStep,
    require_ok_iff,Bool.and_eq_true,Bool.or_eq_true,notLess,v306,v354,v62,v78,decide_eq_true_eq,
    UInt32.le_iff_toNat_le,bne_iff_ne,isZero,ne_eq,←UInt32.toNat_inj,UInt32.toNat_zero,
    f42,f214,n46,resumed,remaining,members,net,paid,debt,claims,deficit,and_assoc]
  apply and_congr_right
  intro cost
  apply and_congr_right
  intro paidDebt
  unfold limit equity at e
  unfold claims cap scale at c
  unfold deficit cap scale at d
  have ca := ReceiptFinalMath.nat (piece s z 62) (by omega)
  have da := ReceiptFinalMath.nat (piece s z 78) (by omega)
  have sub := subtracts (x:=piece s p 338) (y:=piece s z 62) (by omega)
  rw [ReceiptFinalMath.eq,adds (by omega),sub,n338,ca,da,v62,v78,n46]
  simp only [Int.natCast_eq_zero,equity]

theorem committedChecked (a : Before s p r) :
    (∃ u, ReceiptFinalInterval.validate p s = .ok () u ∧
       ReceiptFinalInterval.reserves p u = .ok () t) ↔
      (amounts r ∧ backed r) ∧ t = s := by
  constructor
  · rintro ⟨u,v,f⟩
    obtain ⟨small,rfl⟩ := ReceiptFinalValidate.smaller a v
    obtain ⟨⟨_,_,draw⟩,_⟩ := (initial a.field small).mp f
    have eq := ((ReceiptFinalValidate.checked a (rounds draw small).1).mp v).1
    obtain ⟨b,rfl⟩ := (ReceiptFinalFunded.checked a.field eq).mp f
    exact ⟨⟨eq,b⟩,rfl⟩
  · rintro ⟨⟨eq,b⟩,rfl⟩
    exact ⟨_,(ReceiptFinalValidate.checked a (rounds b.2.2.1 eq.2.2.2.1).1).mpr ⟨eq,rfl⟩,
      (ReceiptFinalFunded.checked a.field eq).mpr ⟨b,rfl⟩⟩

theorem checked (h : Field s p r 370) (k : Field s z g 103) :
    ReceiptFinalInterval.active p z s = .ok () t ↔ active r g ∧ t = s := by
  simp only [ReceiptFinalInterval.active,bind_ok_iff,OwnerContext.one]
  constructor
  · rintro ⟨_,snap,_,cell,_,breach,u,v,w,f,last⟩
    obtain ⟨a,rfl⟩ := (ReceiptFinalSnapshot.snapshotChecked h).mp snap
    obtain ⟨b,rfl⟩ := (ReceiptFinalSnapshot.cellChecked h).mp cell
    obtain ⟨c,rfl⟩ := (ReceiptFinalBreach.checked h a).mp breach
    obtain ⟨d,rfl⟩ := (committedChecked (inputs h a b c)).mp ⟨u,v,f⟩
    have all : committed r := ⟨a,b,c,d⟩
    obtain ⟨resume,rfl⟩ := (progress h k all).mp last
    exact ⟨⟨all,resume⟩,rfl⟩
  · rintro ⟨⟨all,resume⟩,rfl⟩
    obtain ⟨a,b,c,d⟩ := all
    obtain ⟨u,v,w⟩ := (committedChecked (inputs h a b c)).mpr ⟨d,rfl⟩
    exact ⟨_,(ReceiptFinalSnapshot.snapshotChecked h).mpr ⟨a,rfl⟩,
      _,(ReceiptFinalSnapshot.cellChecked h).mpr ⟨b,rfl⟩,
      _,(ReceiptFinalBreach.checked h a).mpr ⟨c,rfl⟩,u,v,_,w,
      (progress h k ⟨a,b,c,d⟩).mpr ⟨resume,rfl⟩⟩

end Program.ReceiptFinalResume
