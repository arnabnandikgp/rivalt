import LaneCashInvalidWidth
import BankReleaseRecord
import RegisterWrite

namespace Program.LaneCashLocation
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts)
open Governance (field)
open TickPriorPage (matchesRecord)
open TickLocationImage (locationBytes)
open BankReleaseLocation (Matches)
variable {s : SvmState} {r b c : Ptr} {a : Accounts} {raw : Raw} {location : Venue.Tick.Location}

theorem matchesRule (im : BytesAt s r raw.data) (sz : raw.data.length = 124) :
    matchesRecord s r location ↔ Matches raw location := by
  have side : s.readU8 (r+82) = byte raw 82 := AccountImage.asByte im 82 (by omega)
  have cell : s.readU8 (r+91) = byte raw 91 := AccountImage.asByte im 91 (by omega)
  have num : s.readU64 (r+83) = word raw 83 := OwnerRead.wordAt im 83 (by omega)
  have count : s.readU64 (r+92) = word raw 92 := OwnerRead.wordAt im 92 (by omega)
  have gen : s.readU64 (r+100) = word raw 100 := OwnerRead.wordAt im 100 (by omega)
  rw [matchesRecord,Matches,side,cell,num,count,gen]

theorem unpack (im : BytesAt s r raw.data) (sz : raw.data.length = 124) (g : Nat)
    (data : field raw 81 27 = Venue.Tick.location location g) :
    BytesAt s (r+81) (locationBytes location) := by
  have head : field raw 81 19 = locationBytes location := by
    have part := congrArg (List.take 19) data
    rw [TickLocationImage.location,List.take_left' (TickLocationImage.length _),
      field,List.take_take] at part
    exact part
  rw [← head]
  exact (RegisterWrite.slice im 81 19 (by omega) (by decide)).1

theorem encoded (im : BytesAt s r raw.data) (sz : raw.data.length = 124)
    (ok : 0 < read raw.data 100 8)
    (data : field raw 81 27 = Venue.Tick.location location (read raw.data 100 8)) :
    byte raw 81 = 1 ∧ matchesRecord s r location := by
  have head := unpack im sz _ data
  obtain ⟨a,b,c⟩ := TickPriorPage.read head
  rw [UInt64.add_assoc] at a b c
  have front : s.readU8 (r+81) = byte raw 81 := AccountImage.asByte im 81 (by omega)
  have first : s.readU8 (r+81) = 1 := TickMemberTag.head head
  have gen : (s.readU64 (r+100)).toNat = read raw.data 100 8 := read64 im 100 (by omega)
  have cnt := read64 head 11 (by rw [TickLocationImage.length];decide)
  have fixed : ([1,location.side] ++ Cross.enc 8 location.page ++
      [UInt8.ofNat location.offset]).length = 11 := by simp [Cross.enc,width]
  rw [UInt64.add_assoc,Wire.read,locationBytes,List.drop_left' fixed,
    List.take_of_length_le (by rw [width];decide),roundTrip _ _ (by decide)] at cnt
  exact ⟨front.symm.trans first,a,b,c,UInt64.toNat_inj.mp cnt,
    UInt64.lt_iff_toNat_lt.mpr (by rw [gen];exact ok)⟩

theorem agreement (im : BytesAt s r raw.data) (sz : raw.data.length = 124) :
    (byte raw 81 = 1 ∧ matchesRecord s r location) ↔
    0 < read raw.data 100 8 ∧
      field raw 81 27 = Venue.Tick.location location (read raw.data 100 8) := by
  constructor
  · exact fun h => BankReleaseRecord.record raw sz h.1 ((matchesRule im sz).mp h.2)
  · exact fun h => encoded im sz h.1 h.2

end Program.LaneCashLocation
