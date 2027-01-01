import AdlPermitResidual

namespace Program.AdlPermitInspect
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)

open WideMemory TickCell
open WideDivide (pack)
open FundSigned (signed)
open TickMemberActive (Fields)
open Venue.Tick (Cell Member)
open TickDelta (Limits)
open CollectSequence (bind)
open AdlPermitExposure (removable subtract)
variable {s t u v : SvmState} {d p m w : Ptr} {x : Member} {c : Cell}
open GovernCheck (Spec)
open AdlPermitResidual (probe)
open TickCellGuard (bitmap)
variable {a : Ptr} {raw : Raw} {i : Nat}

theorem selected (im : BytesAt s a raw.data) (sz : raw.data.length = 4393)
    (above : s.stackSp.toNat ≤ a.toNat) (stack : 128 ≤ s.stackSp.toNat)
    (member : s.stackSp.toNat ≤ m.toNat) (fits : m.toNat+83 ≤ 2^64)
    (h : Fields s m x) (limits : Limits x)
    (off : i < 64) (id : s.readU8 (m+10) = UInt8.ofNat i) :
    Spec s (AdlPermitWitness.inspect a m s) 128
      (occupied raw i ∧ removable (entry raw i) x (s.readU64 (m+19)).toNat) := by
  obtain ⟨pos,cap,_,_⟩ := room im sz off
  have endAt := im.fits
  have width : (UInt64.ofNat i).toNat = i := by rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
  have indexEq : (s.readU8 (m+10)).toUInt64 = UInt64.ofNat i := by
    rw [← UInt64.toNat_inj,id,UInt8.toNat_toUInt64,UInt8.toNat_ofNat',width,
      Nat.mod_eq_of_lt (by omega)]
  have mask : (s.readU64 (a+33)).toNat = Wire.read raw.data 33 8 := read64 im 33 (by omega)
  have same := decoded im sz off
  have count : (s.readU32 (ptr a i)).toNat = (entry raw i).count :=
    congrArg Venue.Tick.Cell.count same
  have small : (UInt64.ofNat i).toNat < 64 := by omega
  have guard := bitmap (s.readU64 (a+33)) _ (s.readU32 (ptr a i)) small
  rw [count,mask,width] at guard
  have space : TickCell.Room s (ptr a i) 128 := ⟨stack,by omega,by omega⟩
  have step := AdlPermitResidual.probed space member fits h limits same
  have ok : UInt64.ofNat i < 64 := UInt64.lt_iff_toNat_lt.mpr small
  rw [AdlPermitWitness.inspect,bind (show loadU8 m 10 s = .ok (s.readU8 (m+10)) s by rfl),indexEq,
    bind (show SolanaM.require (UInt64.ofNat i < 64) 6021 s = .ok () s by
      rw [decide_eq_true ok];rfl)]
  dsimp only
  rw [UInt64.mul_comm _ 60,bind (RouteRule.wordLoad ..),
    bind (show loadU32 (a+41+60*UInt64.ofNat i) 0 s = .ok (s.readU32 (ptr a i)) s by
      simp only [loadU32,rawLoadU32,UInt64.add_zero,ptr])]
  exact GovernCheck.before (fun t => by rw [require_ok_iff,guard];rfl) step

end Program.AdlPermitInspect
