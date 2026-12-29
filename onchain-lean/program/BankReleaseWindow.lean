import BankReleaseBoot

namespace Program.BankReleaseWindow
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open GovernCheck BankReleaseWire
variable {e : Governance.Env} {b : ReleaseRoute.Slots}

open BankReleaseTable
variable {a : Accounts}

open BankReleaseAdmission BankReleaseAuthority

open BankReleasePrefix
open BankWithdrawalTable (segment)
open BankWithdrawalSlot
variable {m : Nat} {ctx count cursor : Ptr}

open BankReleaseWitness BankReleaseAllocate

open BankReleaseBoot
variable {q : Ptr} {ip : Raw} {addr : RiskWire.Keys}

/- A proof-only view of the unmodified input. The first cross slot starts
at 154 and the isolated market at 53. Only that market and its leg enter
the planner. No clearing instruction loads this whole window. -/
def origin (q : Ptr) := q - 101
def view (s : SvmState) (q : Ptr) (ip : Raw) : Raw :=
  {ip with data := BankWire.bytes s (origin q) 1698}

theorem slot : CollectSerialized.slot (origin q) 0 = q+53 := by
  change (q-101)+154 = q+53
  rw [show (154:Ptr) = 101+53 by decide,← UInt64.add_assoc,UInt64.sub_add_cancel]

theorem bounds (tab : BankTable.Table s p xs len) (lo : 7 ≤ xs.length) :
    let q := AccountView.dataPtr (accPtr p xs 3)
    ACC_MEM_LO.toNat ≤ (origin q).toNat ∧ (origin q).toNat+1698 ≤ 2^64 := by
  have low := (BankTable.bound tab (i := 2) (by omega)).base
  have prev := BankSetupSpace.separate tab (i := 2) (j := 3) (by decide) (by omega)
    (by decide : 101 ≤ 10240)
  have offset := BankRegion.offset tab (i := 2) (by omega)
  have top := BankSetupSpace.growth tab (i := 3) (by omega)
  have limit := (accPtr p xs (3+1)).toNat_lt
  change ACC_MEM_LO.toNat ≤ (origin (GovernRoute.data p xs 3)).toNat ∧
    (origin (GovernRoute.data p xs 3)).toNat+1698 ≤ 2^64
  unfold origin
  have n : (101:UInt64).toNat = 101 := rfl
  rw [u64_sub_toNat_noWrap (by omega)]
  omega

theorem leg (im : BytesAt s q ip.data) (sz : ip.data.length = 157) :
    CollectLeg.leg s (q+53) = Venue.Release.leg ip := by
  have n := OwnerDelegate.signedRead (read64 im (53+4) (by omega))
  have g (j : Nat) (le : j ≤ 60) := FundSigned.decode im (53+j) (by omega)
  have b := g 12 (by decide)
  have c := g 28 (by decide)
  have tr := g 44 (by decide)
  have f := g 60 (by decide)
  rw [UInt64.ofNat_add,← UInt64.add_assoc] at n b c tr f
  rw [Venue.Release.leg,CollectLeg.leg,← n,← b,← c,← tr,← f]
  rfl

theorem capture (fit : (origin q).toNat+1698 ≤ 2^64) (ip : Raw) :
    BytesAt s (origin q) (view s q ip).data ∧ (view s q ip).data.length = 1698 := by
  simp only [view]
  exact ⟨BankWire.image fit,BankWire.length s (origin q) 1698⟩

theorem projection (im : BytesAt s q ip.data) (sz : ip.data.length = 157)
    (fit : (origin q).toNat+1698 ≤ 2^64) :
    RiskWire.marketAt (view s q ip) 0 = UInt32.ofNat (Wire.read ip.data 53 4) ∧
    RiskWire.readLeg (view s q ip) 0 = Venue.Release.leg ip := by
  obtain ⟨win,size⟩ := capture (s := s) fit ip
  have word : s.readU32 (q+53) = UInt32.ofNat (Wire.read ip.data 53 4) := by
    rw [← read32 im 53 (by omega),UInt32.ofNat_toNat];rfl
  rw [← CollectDirectory.index (m := view s q ip) win size (by decide : 0 < 16),
    ← CollectLeg.decoded (m := view s q ip) win size 0 (by decide)]
  change s.readU32 (CollectSerialized.slot (origin q) 0) = _ ∧
    CollectLeg.leg s (CollectSerialized.slot (origin q) 0) = _
  rw [slot];exact ⟨word,leg im sz⟩

end Program.BankReleaseWindow
