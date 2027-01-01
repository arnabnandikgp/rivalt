import PlacementRequestPass
import LaneCashLeg

namespace Program.PlacementTickEntry
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open CollectSequence (bind)
open LaneCashLeg (inspect spent)
variable {s t v : SvmState} {ctx r a l : Ptr} {rec ip layout : Raw}

def header (r l : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU32 r 75) == (← loadU32 l 42) &&
    (← loadU16 r 79) < (← loadU16 l 54)) 6023

def Aligned (rec layout : Raw) :=
  Wire.read rec.data 75 4 = Wire.read layout.data 42 4 ∧
    Wire.read rec.data 79 2 < Wire.read layout.data 54 2

theorem parts (ctx r a l : Ptr) :
    PlacementDeparture.prepare ctx r a l = (do
      header r l
      inspect a
      Tick.before ctx r a l : SolanaM Unit) := by
  simp only [PlacementDeparture.prepare,header,inspect,GovernRole.assoc,
    PlacementPortfolio.size,PlacementDraft.short,CollectLeg.size,CollectLeg.short,decide_eq_true_eq]

theorem layoutCheck (rc : BytesAt s r rec.data) (rl : rec.data.length = 124)
    (lay : BytesAt s l layout.data) (ll : layout.data.length = 64) :
    header r l s = .ok () t ↔ Aligned rec layout ∧ t = s := by
  have ex : (s.readU32 (r+75)).toNat = Wire.read rec.data 75 4 := read32 rc 75 (by omega)
  have market : (s.readU32 (l+42)).toNat = Wire.read layout.data 42 4 := read32 lay 42 (by omega)
  have shard : (s.readU16 (r+79)).toNat = Wire.read rec.data 79 2 := OwnerRead.read16 rc 79 (by omega)
  have limit : (s.readU16 (l+54)).toNat = Wire.read layout.data 54 2 := OwnerRead.read16 lay 54 (by omega)
  rw [header,bind (RouteRule.intLoad ..),bind (RouteRule.intLoad ..),
    bind (RouteRule.halfLoad ..),bind (RouteRule.halfLoad ..),require_ok_iff,
    Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,← UInt32.toNat_inj,UInt16.lt_iff_toNat_lt,
    ex,market,shard,limit]
  rfl

theorem leg (im : BytesAt s a ip.data) (len : ip.data.length = 157)
    (room : 48 ≤ s.stackSp.toNat) (above : s.stackSp.toNat ≤ a.toNat) :
    GovernCheck.Spec s (inspect a s) (spent s a) (Portfolio.validLeg (Venue.Release.leg ip) = true) := by
  have cap := im.fits
  have pos : (a+53).toNat = a.toNat+53 := u64_add_ofNat_toNat_noWrap (k:=53) (by omega)
  have space : CollectMagnitudes.Space s (a+53) := ⟨room,by omega,by omega⟩
  let q := s.readU64 (a+53+4)
  have spec := CollectPosition.checked space (CollectLeg.quantity q).1 (CollectLeg.quantity q).2
  rw [BankReleaseWindow.leg im len] at spec
  unfold q at spec
  rw [UInt64.add_assoc] at spec
  exact spec

end Program.PlacementTickEntry
