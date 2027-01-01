import LaneCashCompare

namespace Program.LaneCashFunded
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneEndCredit (unit limit)
open LaneCashHealth (normal stress unpaid funded Policy)
open LaneCashDebt (charge used)
open LaneCashMove (Funds post)
open Portfolio (Row due)
open WideMemory (value Fits Apart Stored)
variable {s t u : SvmState} {ctx ip n : Ptr} {x : Row} {p : Policy} {m : Funds}

open LaneCashBound (Enough Totals)
open LaneCashSpare (Frame)

def allowed (m : Funds) (n : Nat) (x : Row) (p : Policy) : Prop :=
  let d := (due x).toNat
  let y := post m d n
  charge d m.fraction + n ≤ m.cash ∧ LaneCashHealth.admits x p y.cash y.fraction = true

def Holds (s : SvmState) (ctx ip n : Ptr) (m : Funds) (x : Row) (p : Policy) : Prop :=
  (allowed m n.toNat x p ∧ ∃ t, Frame s t ∧ LaneCashRisk.funded ctx ip n s =
    .ok (UInt64.ofNat (post m (due x).toNat n.toNat).cash) t) ∨
  (¬ allowed m n.toNat x p ∧ ∃ t, (s = t ∨ Frame s t) ∧
    LaneCashRisk.funded ctx ip n s = .err 6012 t)

theorem exactSpare (c d a h i b : Nat) (bound : c < 2^64) :
    (UInt64.ofNat (c-d-a-h-i-b)).toNat = c-d-a-h-i-b :=
  Nat.mod_eq_of_lt (by omega)

theorem decision (r : Totals s ctx ip m x p)
    (cap : funded m.cash m.fraction) (rate : p.stressBps ≤ 10000)
    (space : 32 ≤ s.stackSp.toNat) (below : s.stackSp.toNat ≤ ctx.toNat)
    (room : ctx.toNat+472 ≤ 2^64) (n : Ptr) :
    Holds s ctx ip n m x p := by
  let d := (due x).toNat
  let k := charge d m.fraction
  let left := m.cash-k-n.toNat
  let spare := left-p.reservedCash-normal x-stress x p
  let extra := m.fraction-used d m.fraction
  have fit : m.cash < 2^64 := r.cash ▸ (s.readU64 (ip+45)).toNat_lt
  have rest : (s.readU64 (ctx+464)).toNat = extra := by
    have eq := r.rest
    unfold extra d
    omega
  have iff : allowed m n.toNat x p ↔
      k+n.toNat+p.reservedCash+normal x+stress x p ≤ m.cash ∧
      unpaid x ≤ spare*unit+extra := (LaneCashBound.ready (x:=x) (p:=p) cap rate n.toNat).symm
  obtain ⟨one,two⟩ := LaneCashBound.snapshot r
  have test := LaneCashCapacity.test s ctx (s.readU64 (ip+45)) (s.readU64 (ip+137))
    (s.readU64 (ctx+144)) n _ _ one two
  rw [r.cost,r.cash,r.held] at test
  change _ = if k+n.toNat+p.reservedCash+normal x+stress x p ≤ m.cash then
    SvmStep.ok (UInt64.ofNat left,UInt64.ofNat spare) s else .err 6012 s at test
  by_cases ok : k+n.toNat+p.reservedCash+normal x+stress x p ≤ m.cash
  · rw [ite_eq_left ok] at test
    obtain ⟨t,frame,last⟩ := LaneCashCompare.compare s ctx (UInt64.ofNat left)
      (UInt64.ofNat spare) space below room
    have eq : (UInt64.ofNat spare).toNat = spare := exactSpare _ _ _ _ _ _ fit
    rw [r.loss,eq,rest] at last
    by_cases enough : unpaid x ≤ spare*unit+extra
    · refine Or.inl ⟨iff.mpr ⟨ok,enough⟩,t,frame,?_⟩
      rw [LaneCashCompare.factor,CollectSequence.bind test]
      exact last.trans (ite_eq_left enough)
    · refine Or.inr ⟨fun h => enough (iff.mp h).2,t,Or.inr frame,?_⟩
      rw [LaneCashCompare.factor,CollectSequence.bind test]
      exact last.trans (ite_eq_right enough)
  · rw [ite_eq_right ok] at test
    refine Or.inr ⟨fun h => ok (iff.mp h).1,s,Or.inl rfl,?_⟩
    rw [LaneCashCompare.factor,CollectSequence.refused test]

end Program.LaneCashFunded
