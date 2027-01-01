import PlacementLocal
import PlacementPricing

namespace Program.PlacementWireStart
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlacementArea (Space Layout)
open PlacementExposure (Reads)
open Portfolio (Row validLeg)
open GovernInput (Frame)
open CollectSequence (bind refused)
variable {s t : SvmState} {p slot a ix cash prior : Ptr} {x : Row} {msg snap : Bytes}

def read (p slot a ix cash prior : Ptr) : SolanaM Ptr := do
  PlacementGate.single p slot a cash 0 prior (← loadU64 ix 84)
    (← loadU64 ix 68) (← loadU64 ix 11) (← loadU64 ix 108) ((← loadU8 ix 67) == 1)
    ((← loadU8 a 213) != 0) ((← loadU8 ix 10) == 1)

theorem carry {k : Nat} (data : Reads s p slot a x) (fr : Frame s t k)
    (top : p.toNat+96 = s.stackSp.toNat) : Reads t p slot a x := by
  let u := { t with stackSp := s.stackSp }
  have tail : FundScratch.Tail s u (p.toNat+96) :=
    ⟨fun j h => fr.keep j (by omega),rfl,fr.trace⟩
  have saved := data.above tail
  exact ⟨data.area,⟨saved.fields.leg,saved.fields.index⟩,saved.price,saved.rate⟩

/-- Both outcomes bound all scratch consumption before pricing.
The caller supplies no result for the old position check. -/
theorem start (room : 192 ≤ s.stackSp.toNat) (data : Reads s (s.stackSp-96) slot a x)
    (ix cash prior : Ptr) :
    let p := s.stackSp-96
    ∃ t k, 96 ≤ k ∧ k ≤ 144 ∧ Frame s t k ∧ Reads t p slot a x ∧
      PlacementFlat.wire slot ix a cash prior s =
        if validLeg x.leg then read p slot a ix cash prior t else .err 6012 t := by
  intro p
  have level : p.toNat+96 = s.stackSp.toNat := by
    unfold p
    rw [u64_sub_toNat_noWrap (by change 96 ≤ s.stackSp.toNat;omega),show (96:Ptr).toNat = 96 by rfl]
    omega
  let u := { s with stackSp := p }
  have alloc : stackAlloc 96 s = .ok p u := rfl
  have fr : Frame s u 96 := ⟨level,fun _ _ => rfl,rfl⟩
  have sp : CollectMagnitudes.Space u slot := by
    have lo : p.toNat+96 ≤ slot.toNat := data.area.slotLo
    exact ⟨show 48 ≤ p.toNat by omega,show p.toNat ≤ slot.toNat by omega,data.area.slotHi⟩
  let q := s.readU64 (slot+4)
  have side := PlacementDraftSize.size q
  obtain ⟨t,k,small,frame,done⟩ := PlacementPositionResult.all sp side.1 side.2
  have old : CollectLeg.leg u slot = x.leg := data.fields.leg
  rw [old] at done
  have both := GovernInput.compose fr frame
  refine ⟨t,96+k,by omega,by omega,both,carry data both level,?_⟩
  have get : loadU64 slot 4 s = .ok q s := rfl
  rw [PlacementFlat.wire,bind get,bind alloc]
  split at done
  · rename_i ok
    rw [bind done,ite_eq_left ok]
    rfl
  · rename_i bad
    rw [refused done,ite_eq_right bad]

end Program.PlacementWireStart
