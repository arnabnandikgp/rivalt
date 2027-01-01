import CancelKeeperChecked
import CancelKeeperGate
import PlacementExposure

namespace Program.CancelKeeperReads
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open Portfolio (Row quantum unit)
open PlacementPreview (sound)
open CollectContribution (gross price)
variable {x : Row} {xs : List Row} {cash : Nat}

open PlacementArea (Space Frame Layout)
open WideMemory (value)
open WideDivide (pack)
open CollectSequence (bind)
open CancelHealth (equity exposed weight weights claim breach)
variable {s t : SvmState} {p a slot n m r : Ptr} {short : Bool}
open CancelKeeperBalance (Balance Input)
open CancelKeeperTotals (finish)

open PlacementExposure (Reads)
open CollectLeg (leg)
variable {v : SvmState} {ma risk : Raw} {i : Nat}

/-- Initial and maintenance rates are distinct fields. The neighboring
initial rate is validated by the risk loader but is not a keeper input. -/
structure Data (s : SvmState) (p slot a : Ptr) (x : Row) : Prop where
  view : Reads s p slot a x
  rate : (s.readU16 (a+179)).toNat = x.maintenance.toNat

theorem fromRow (view : Reads s p slot a (CollectRates.row ma risk i))
    (im : BytesAt s a risk.data) (len : risk.data.length = 243) :
    Data s p slot a (CollectRates.row ma risk i) := by
  refine ⟨view,?_⟩
  have mm : (s.readU16 (a+179)).toNat = Wire.read risk.data 179 2 :=
    OwnerRead.read16 im 179 (by omega)
  simp only [CollectRates.row,mm,Int.toNat_natCast]

variable (d : Data s p slot a x)
include d

theorem Data.input :
    Input s p slot a (PlacementPortfolio.size (s.readU64 (slot+4))) (s.readU64 (a+135))
      (s.readU16 (a+179)).toUInt64 (decide (s.readU64 (slot+4) ≥ 0x8000000000000000)) x :=
  ⟨d.view.area,d.view.fields,d.view.input.size,d.view.input.sign,d.view.price,
    by rw [UInt16.toNat_toUInt64,d.rate]⟩

theorem Data.seen : (s.readU64 (slot+4) != 0) = (x.leg.q != 0) := by
  have size := d.input.size
  apply Bool.eq_iff_iff.mpr
  rw [bne_iff_ne,bne_iff_ne]
  have q : (s.readU64 (slot+4)).toBitVec.toInt = x.leg.q := by rw [← d.view.fields.leg];rfl
  have dir : s.readU64 (slot+4) = 0 → x.leg.q = 0 := by
    intro z
    rw [← q,z]
    rfl
  constructor
  · intro ne z
    rw [z,Int.natAbs_zero,← UInt64.toNat_zero,UInt64.toNat_inj] at size
    unfold PlacementPortfolio.size at size
    split at size
    · exact ne (by
        have both := congrArg (fun z : Ptr => z + s.readU64 (slot+4)) size
        simpa only [UInt64.sub_add_cancel,UInt64.zero_add] using both.symm)
    · exact ne size
  · exact mt dir

theorem Data.advance {used : Nat} (low : s.stackSp.toNat ≤ p.toNat)
    (step : GovernInput.Frame s t used) :
    Data t p slot a x ∧ (s.readU64 (slot+4)) = t.readU64 (slot+4) := by
  have trail : FundScratch.Tail s {t with stackSp := s.stackSp} (p.toNat+96) :=
    ⟨fun j above => step.keep _ (by omega),rfl,step.trace⟩
  obtain ⟨_,_,_,_⟩ := d.view.area
  have pos : (slot+4).toNat = slot.toNat+4 := u64_add_ofNat_toNat_noWrap (k:=4) (by omega)
  have rate : (a+179).toNat = a.toNat+179 := u64_add_ofNat_toNat_noWrap (k:=179) (by omega)
  have view := d.view.above trail
  have rateEq : t.readU16 (a+179) = s.readU16 (a+179) :=
    CollectMargin.half (t:={t with stackSp := s.stackSp}) (p:=a+179) trail (by omega) (by omega)
  refine ⟨⟨⟨view.area,⟨view.fields.leg,view.fields.index⟩,view.price,view.rate⟩,by rw [rateEq,d.rate]⟩,?_⟩
  exact (FundScratch.Tail.word (t:={t with stackSp := s.stackSp}) trail (p:=slot+4) (by omega) (by omega)).symm

end Program.CancelKeeperReads
