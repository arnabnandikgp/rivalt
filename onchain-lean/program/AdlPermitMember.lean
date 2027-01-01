import PlacementMemberWidth
import LaneCashMemberWords

namespace Program.AdlPermitMember
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind refused)
open TickMemberWeight (Words member)
open TickMemberFrame (Separate)
open TickMemberRead (orders)
open Venue.Release (leg)
open WideMemory (value Fits)
open WideDivide (pack)
variable {s t u v w : SvmState} {dst ip r l q cash fraction scale : Ptr} {raw : Raw}

structure Source (s : SvmState) (dst ip : Ptr) (raw : Raw) : Prop where
  data : BytesAt s ip raw.data
  size : raw.data.length = 157
  valid : Portfolio.validLeg (leg raw) = true
  room : 96 ≤ s.stackSp.toNat
  low : s.stackSp.toNat ≤ dst.toNat
  apart : dst.toNat+83 ≤ ip.toNat

def Sized (raw : Raw) (scale : Ptr) :=
  orders raw = false → (leg raw).q ≠ 0 → 0 < scale.toNat ∧ scale.toNat ≤ 10^15

variable (h : Source s dst ip raw)
include h

theorem words :
    Separate s ip (ip+81) ∧ Words s dst ip (ip+81) (Venue.Release.leg raw) := by
  have above := h.low
  have sep := h.apart
  have endAt := h.data.fits
  have len := h.size
  have pos (i : Nat) (hi : i ≤ 113) :
      (ip+UInt64.ofNat i).toNat = ip.toNat+i := u64_add_ofNat_toNat_noWrap (by omega)
  have b : (ip+65).toNat = ip.toNat+65 := pos 65 (by decide)
  have c : (ip+81).toNat = ip.toNat+81 := pos 81 (by decide)
  have tr : (ip+81+16).toNat = ip.toNat+97 := by rw [UInt64.add_assoc];exact pos 97 (by decide)
  have fu : (ip+81+32).toNat = ip.toNat+113 := by rw [UInt64.add_assoc];exact pos 113 (by decide)
  have data (i : Nat) (hi : i ≤ 113) :
      value s (ip+UInt64.ofNat i) = pack (RiskWire.signed raw.data i 16) :=
    CollectPending.packed s _ (FundSigned.decode h.data i (by omega))
  refine ⟨⟨by omega,by omega,by omega,by omega⟩,
    ⟨⟨by unfold Fits;omega,by omega,data 65 (by decide)⟩,
    ⟨by unfold Fits;omega,by omega,data 81 (by decide)⟩,⟨by unfold Fits;omega,by omega,?_⟩,
    ⟨by unfold Fits;omega,by omega,?_⟩⟩⟩
  · rw [UInt64.add_assoc];exact data 97 (by decide)
  · rw [UInt64.add_assoc];exact data 113 (by decide)

theorem inputs (valid : Sized raw scale) :
    TickMemberImage.Inputs s dst ip (ip+81) scale (s.readU64 (ip+149))
      (leg raw) (orders raw) := by
  have above := h.low
  have sep := h.apart
  have endAt := h.data.fits
  have len := h.size
  obtain ⟨q,num,_⟩ := LaneCashMemberWords.qty raw h.size h.data
  refine ⟨⟨h.room,by omega,by omega⟩,by omega,by omega,rfl,q,num,?_⟩
  intro off live
  have bound := LaneCashFields.priorBound h.valid
  exact ⟨(words h).1,(words h).2,⟨by omega,bound.2⟩,valid off live,bound.1⟩


open TickMemberFunds (allowed)
open TickMemberImage (LocationOK Image)
open PlacementMemberWidth (liveWidth)
omit h

theorem necessary (h : Source s dst ip raw)
    (op : Tick.memberImage dst ip (ip+81) cash scale s = .ok () t) :
    Sized raw scale := by
  intro pending nonzero
  have ok : allowed cash (s.readU64 (ip+149)) := by
    apply Classical.byContradiction
    intro bad
    rw [TickMemberRoute.invalid _ _ _ _ _ _ bad] at op
    contradiction
  have above := h.low
  have sep := h.apart
  have endAt := h.data.fits
  have len := h.size
  have order : (ip+145).toNat = ip.toNat+145 := u64_add_ofNat_toNat_noWrap (k:=145) (by omega)
  obtain ⟨u,clear,out⟩ := TickMemberClear.run s (by omega : dst.toNat+83 ≤ 2^64) cash
  have stable : u.readU32 (ip+145) = s.readU32 (ip+145) := by
    apply MemBytes.readU32_of_mem_eq (by omega)
    intro j lo hi
    exact out.frame.keep j (by omega) (by omega)
  obtain ⟨q,num,_⟩ := LaneCashMemberWords.qty raw h.size h.data
  change (s.readU32 (ip+145) != 0) = orders raw at num
  rw [TickMemberRoute.route clear ok rfl rfl stable,TickMemberRoute.branch,num,pending] at op
  simp only [Bool.false_eq_true,ite_false,TickMemberImage.zero,q,nonzero] at op
  exact liveWidth op

def Eligible (raw : Raw) (cash fraction scale : Ptr) :=
  Sized raw scale ∧ allowed cash fraction ∧ LocationOK (leg raw) cash fraction scale (orders raw)

theorem decision (h : Source s dst ip raw) :
    let step := Tick.memberImage dst ip (ip+81) cash scale s
    ((∃ t, step = .ok () t) ↔ Eligible raw cash (s.readU64 (ip+149)) scale) ∧
    (∀ t, step = .ok () t →
      Image s t dst cash (s.readU64 (ip+149)) scale (leg raw) (orders raw)) := by
  refine ⟨⟨?_,?_⟩,?_⟩
  · rintro ⟨t,op⟩
    have size := necessary h op
    exact ⟨size,(TickMemberImage.decision (inputs h size) cash).2.2.2.mp ⟨t,op⟩⟩
  · rintro ⟨size,rest⟩
    exact (TickMemberImage.decision (inputs h size) cash).2.2.2.mpr rest
  · intro t op
    exact (TickMemberImage.decision (inputs h (necessary h op)) cash).2.2.1 t op

end Program.AdlPermitMember
