import SweepFeesPending

namespace Program.SweepFeesClassify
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

structure Balances (s : SvmState) (q : Slots) (b : Bundle) : Prop where
  ledger : BytesAt s (dataPtr q.l) b.l.raw.data
  fees : BytesAt s (dataPtr q.f) b.f.raw.data
  ins : BytesAt s (dataPtr q.i) b.i.raw.data
  vault : BytesAt s (dataPtr q.v) b.v.raw.data
  source : BytesAt s (dataPtr q.w) b.w.raw.data

theorem widths (head : header rt b) :
    76 ≤ b.l.raw.data.length ∧ 69 ≤ b.f.raw.data.length ∧ 92 ≤ b.i.raw.data.length ∧
    b.v.raw.data.length = 165 ∧ b.w.raw.data.length = 165 :=
  ⟨head.2.2.1.2.2.1,head.2.2.2.2.1.2.2.1,head.1.2.2.1.2.2.1,
    head.2.1.2.2.2.2.1.2.2.1,head.2.1.2.2.2.2.2.2.2.1⟩

def check (q : Slots) (n : Ptr) : SolanaM Unit := do
  if n != 0 then SweepFees.classify (dataPtr q.l) (dataPtr q.f) n

variable (head : header rt b) (im : Balances s q b) (eq : n.toNat = atoms b)
include head im eq

theorem classify : check q n s = .ok () t ↔ before b ∧ t = s := by
  obtain ⟨lw,fw,_,_,_⟩ := widths head
  have old : s.mem (dataPtr q.f+60) = byte b.f.raw 60 := AccountImage.asByte im.fees 60 (by omega)
  have i : s.readU64 (dataPtr q.f+52) = word b.f.raw 52 := OwnerRead.wordAt im.fees 52 (by omega)
  have r : s.readU64 (dataPtr q.f+44) = word b.f.raw 44 := OwnerRead.wordAt im.fees 44 (by omega)
  have a : s.readU64 (dataPtr q.l+44) = word b.l.raw 44 := OwnerRead.wordAt im.ledger 44 (by omega)
  have limit : (n <= Cash.cap && byte b.f.raw 60 < 4) = true ↔ atoms b ≤ cap ∧ carry b < 4 := by
    rw [Bool.and_eq_true,decide_eq_true_eq,decide_eq_true_eq,UInt64.le_iff_toNat_le,
      UInt8.lt_iff_toNat_lt,eq]
    rfl
  by_cases zero : n = 0
  · have h : atoms b = 0 := by rw [←eq,zero];rfl
    simp [check,zero,before,h,Pure.pure,SolanaM.pure,eq_comm]
  have nonzero : atoms b ≠ 0 := fun h => zero (UInt64.toNat_inj.mp (eq.trans h))
  simp [check,zero]
  simp only [SweepFees.classify,Bind.bind,SolanaM.bind,loadU8,rawLoadU8,SvmState.readU8,
    old,SolanaM.require,limit,loadU64,rawLoadU64]
  by_cases small : atoms b ≤ cap ∧ carry b < 4
  · have split := SweepFeesMath.split eq small.1 small.2
    rw [ite_eq_left small]
    simp only [SolanaM.pure,i]
    rw [SweepFeesMath.sum,split.insurance,wordNat]
    have small' : before b ↔ payout b < 2^64 ∧ protocol b+retained b < 2^64 ∧
        allocated b ≤ cap ∧ atoms b ≤ active b := by simp only [before,nonzero,small.1,small.2,
          false_or,true_and]
    rw [small']
    unfold payout accrued protocol
    by_cases hi : Wire.read b.f.raw.data 52 8 + share b < 2^64
    · simp only [hi,ite_true,true_and,r]
      rw [SweepFeesMath.sum,split.withholding,wordNat]
      by_cases hr : Wire.read b.f.raw.data 44 8 + retained b < 2^64
      · simp only [hr,ite_true,true_and,SweepFeesMath.total im.ledger lw]
        by_cases la : allocated b ≤ cap
        · simp only [la,ite_true,true_and,a,decide_eq_true_eq,UInt64.le_iff_toNat_le,wordNat,eq,active]
          split <;> simp [*,SolanaM.pure,SolanaM.fail,eq_comm]
        · simp [la]
      · simp [hr]
    · simp [hi]
  · rw [ite_eq_right small]
    simp only [SolanaM.fail,reduceCtorEq]
    simp only [false_iff]
    rintro ⟨h,_⟩
    unfold before at h
    omega

end Program.SweepFeesClassify
