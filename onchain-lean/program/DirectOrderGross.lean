import DirectOrderRow

namespace Program.DirectOrderGross
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind)
open PlaceShape (bit)
open FillIntentRows (Shape count)
open DirectOrder (offset)
variable {s t : SvmState} {p len n m : Ptr} {msg ix : Bytes}
open DirectOrderFill (cap selected)
open DirectOrderMenu (Submitted start)
open PackedBytes (atOffset)
variable {i a b c x y z : Ptr}

def Price (ix msg : Bytes) (x y z : Ptr) :=
  if bit ix 39 == 1 then x.toNat+y.toNat+z.toNat ≤ Wire.read msg 0 8
  else Wire.read msg 0 8 ≤ x.toNat+y.toNat+z.toNat

theorem quoted (im : BytesAt s p ix) (fmt : Shape ix) (table : BytesAt s m msg)
    (fit : RankLength.Fits msg) (bound : x.toNat + y.toNat + z.toNat ≤ 10^15) :
    cap p m x y z s = .ok () t ↔ Price ix msg x y z ∧ t = s := by
  have hi := fmt.1
  have side : s.readU8 (p+39) = bit ix 39 := PlaceShape.byteAt im 39 (by omega)
  have limit : (s.readU64 (m+0)).toNat = Wire.read msg 0 8 := read64 table 0
    (by unfold RankLength.Fits RankLength.start at fit;omega)
  rw [cap,bind (RouteRule.byteLoad ..),bind (RouteRule.wordLoad ..),require_ok_iff,
    FillFee.grossIff,side,limit,FillVolume.sum (by omega)]
  rfl

def Bound (ix : Bytes) (i a b c x y z : Ptr) :=
  DirectOrderRow.Chosen (ix.drop (start ix)) i a b c ∧ Price ix (ix.drop (start ix)) x y z

theorem complete (im : BytesAt s p ix) (size : len.toNat = ix.length)
    (fmt : Shape ix) (ok : Submitted ix) (amt : FillIntentPrice.AllowedAt ix a b c x y z) :
    selected p i a b c x y z s = .ok () t ↔ Bound ix i a b c x y z ∧ t = s := by
  have span := fmt.1
  have n : (s.readU32 (p+112)).toUInt64.toNat = count ix := by
    rw [UInt32.toNat_toUInt64];exact read32 im 112 (by omega)
  have sub := RouteAccepted.part im (start ix) span
  have ptr : p+offset (s.readU32 (p+112)).toUInt64 = atOffset p (start ix) := by
    rw [atOffset,← DirectOrderMenu.width fmt n size,UInt64.ofNat_toNat]
  have bound : x.toNat + y.toNat + z.toNat ≤ 10^15 := amt.2.2.2.2.2.2.2.1
  rw [selected,bind (RouteRule.intLoad ..),ptr,Bound]
  exact RestingRows.first (fun _ => DirectOrderRow.complete sub ok.1 (n.trans ok.2.1.2.2.1))
    (quoted im fmt sub ok.1 bound)

end Program.DirectOrderGross
