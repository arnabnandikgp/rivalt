import PlacementTickWindow
import LaneCashMemberWords

namespace Program.PlacementMemberSource
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind refused)
open TickMemberWeight (Words member)
open TickMemberFrame (Separate)
open TickMemberRead (orders)
open Venue.Release (leg)
open WideMemory (value Fits)
open WideDivide (pack)
variable {s t u v w : SvmState} {ctx ip r l dst q cash fraction scale : Ptr} {raw : Raw}

structure Source (s : SvmState) (ctx ip : Ptr) (raw : Raw) : Prop where
  data : BytesAt s ip raw.data
  size : raw.data.length = 157
  valid : Portfolio.validLeg (leg raw) = true
  room : 96 ≤ s.stackSp.toNat
  low : s.stackSp.toNat ≤ ctx.toNat
  apart : ctx.toNat+424 ≤ ip.toNat

def Sized (raw : Raw) (scale : Ptr) :=
  orders raw = false → (leg raw).q ≠ 0 → 0 < scale.toNat ∧ scale.toNat ≤ 10^15

variable (h : Source s ctx ip raw)
include h

theorem words :
    Separate s ip (ip+81) ∧ Words s (ctx+240) ip (ip+81) (Venue.Release.leg raw) := by
  have above := h.low
  have sep := h.apart
  have endAt := h.data.fits
  have len := h.size
  have d : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k:=240) (by omega)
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
    TickMemberImage.Inputs s (ctx+240) ip (ip+81) scale (s.readU64 (ip+149))
      (leg raw) (orders raw) := by
  have above := h.low
  have sep := h.apart
  have endAt := h.data.fits
  have len := h.size
  have d : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k:=240) (by omega)
  obtain ⟨q,num,_⟩ := LaneCashMemberWords.qty raw h.size h.data
  refine ⟨⟨h.room,by omega,by omega⟩,by omega,by omega,rfl,q,num,?_⟩
  intro off live
  have bound := LaneCashFields.priorBound h.valid
  exact ⟨(words h).1,(words h).2,⟨by omega,bound.2⟩,valid off live,bound.1⟩

end Program.PlacementMemberSource
