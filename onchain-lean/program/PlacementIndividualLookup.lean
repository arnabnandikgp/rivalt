import PlacementIndividualCoverage

namespace Program.PlacementIndividualLookup
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput (Frame)
open PlacementBankStep (Ready)
open PlacementBankClock (Read)
open PlacementBranchStart (prepared buffer)
open MakerClock (stamp)
open AccountImage (KeyAt)
open PlacementIndividualRoute (legacy result)
open PlacementIndividualSetup (base)
variable {s t z : SvmState} {p len height : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {k : Key} {bump : UInt8}

/-- Construct the actual legacy call from its observed address response,
without assuming that the rest of the instruction succeeds. -/
theorem returned (_h : PlacementRawEntry.Runtime s p xs len e)
    (_ready : Ready s p xs len height e false) (rd : Read s t e)
    (room : 5544 ≤ s.stackSp.toNat) (found : result t p len xs = some (k,bump)) :
    ∃ z, legacy t p len xs (prepared (stamp t)) = .ok bump z ∧
      Frame (stamp t) z 96 ∧ KeyAt z (buffer (stamp t)) k ∧
      z.readU8 (buffer (stamp t)+32) = bump := by
  have lev := rd.frame.level
  have initial := PlacementBranchStart.frame (s:=stamp t) (by omega)
  have level : (buffer (stamp t)).toNat+40 = (stamp t).stackSp.toNat := initial.level
  obtain ⟨z,call,address,stored,later⟩ := PlacementLegacyFind.returned initial
    (by change 56 ≤ (buffer (stamp t)).toNat;omega) (by omega) found
  exact ⟨z,call,later,address,stored⟩

/-- The clock, legacy lookup and portfolio header consume 792, 96 and
256 bytes respectively, independent of the returned address. -/
theorem ctx (rd : Read s t e) (fr : Frame (stamp t) z 96)
    (room : 5544 ≤ s.stackSp.toNat) : base z = s.stackSp - 1144 := by
  have clock := rd.frame.level
  have afterLookup := fr.level
  have stack := (PlacementIndividualSetup.alloc (z:=z) (by omega)).2
  rw [← UInt64.toNat_inj,u64_sub_toNat_noWrap (by change 1144 ≤ s.stackSp.toNat;omega),
    show (1144:Ptr).toNat = 1144 by rfl]
  omega

end Program.PlacementIndividualLookup
