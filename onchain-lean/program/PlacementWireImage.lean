import PlacementWireResult

namespace Program.PlacementWireImage
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlacementArea (Space Layout)
open PlacementExposure (Reads)
open Portfolio (Row validLeg)
open GovernInput (Frame)
open CollectSequence (bind refused)
variable {s t : SvmState} {p slot a ix cash prior : Ptr} {x : Row} {msg snap : Bytes}
variable {risk : Raw} {raw : Bytes}

def row (raw : Bytes) (risk : Raw) : Row :=
  ⟨UInt32.ofNat (Wire.read raw 0 4),
    ⟨RiskWire.signed raw 4 8,RiskWire.signed raw 12 16,RiskWire.signed raw 44 16,
      RiskWire.signed raw 60 16,RiskWire.signed raw 28 16⟩,
    RiskWire.signed risk.data 135 16 * Portfolio.quantum,RiskWire.signed risk.data 181 16,
    Wire.read risk.data 177 2,Wire.read risk.data 179 2⟩

theorem rates (valid : ActivateBounds.Valid risk) (raw : Bytes) : CollectRow.Rates (row raw risk) :=
  (CollectRates.valid risk risk 0).mp valid

theorem fields (im : BytesAt s slot raw) (len : 76 ≤ raw.length)
    (snap : BytesAt s a risk.data) (width : risk.data.length = 243)
    (valid : ActivateBounds.Valid risk) (low : p.toNat+96 ≤ slot.toNat)
    (above : p.toNat+96 ≤ a.toNat) : Reads s p slot a (row raw risk) := by
  have := im.fits
  have := snap.fits
  refine ⟨⟨low,by omega,above,by omega⟩,⟨?_,FundSigned.decode snap 181 (by omega)⟩,?_,?_⟩
  · have q := OwnerDelegate.signedRead (read64 im 4 (by omega))
    have b := FundSigned.decode im 12 (by omega)
    have t := FundSigned.decode im 44 (by omega)
    have f := FundSigned.decode im 60 (by omega)
    have c := FundSigned.decode im 28 (by omega)
    rw [row,CollectLeg.leg,← q,← b,← t,← f,← c]
    rfl
  · have eq : RiskWire.signed risk.data 135 16 = ActivateProof.pair (s.readU64 (a+135))
        (s.readU64 (a+143)) := ActivateBounds.signed snap 135 (by omega)
    have hi := ((CollectRates.price _ _).mpr ⟨eq ▸ valid.1,eq ▸ valid.2.1⟩).2.2
    simp only [CollectContribution.price,row,eq,hi,ActivateProof.pair,UInt64.toNat_zero,Portfolio.quantum]
    split <;> omega
  · have init : (s.readU16 (a+177)).toNat = Wire.read risk.data 177 2 := OwnerRead.read16 snap 177 (by omega)
    simp only [row,init,Int.toNat_natCast]

structure Bank (s : SvmState) (slot a ix : Ptr) (raw msg : Bytes) (risk : Raw) : Prop where
  room : 192 ≤ s.stackSp.toNat
  position : BytesAt s slot raw
  len : 76 ≤ raw.length
  low : s.stackSp.toNat ≤ slot.toNat
  im : BytesAt s ix msg
  size : 152 ≤ msg.length
  above : s.stackSp.toNat ≤ ix.toNat
  snapshot : BytesAt s a risk.data
  width : risk.data.length = 243
  valid : ActivateBounds.Valid risk
  high : s.stackSp.toNat ≤ a.toNat
  market : Wire.read msg 63 4 = Wire.read raw 0 4

theorem Bank.input (h : Bank s slot a ix raw msg risk) :
    PlacementWireResult.Input s slot a ix msg risk.data (row raw risk) := by
  have room := h.room
  have top : (s.stackSp-96).toNat+96 = s.stackSp.toNat := by
    rw [u64_sub_toNat_noWrap (by change 96 ≤ s.stackSp.toNat;omega),show (96:Ptr).toNat = 96 by rfl]
    omega
  exact ⟨room,fields h.position h.len h.snapshot h.width h.valid
    (top ▸ h.low) (top ▸ h.high),rates h.valid raw,h.im,h.size,h.above,h.snapshot,h.width⟩

theorem Bank.marketId (h : Bank s slot a ix raw msg risk) :
    Wire.read msg 63 4 = (row raw risk).market.toNat := by
  have w := read32 h.position 0 (by have := h.len;omega)
  simp only [row,h.market,← w,UInt32.ofNat_toNat]

end Program.PlacementWireImage
