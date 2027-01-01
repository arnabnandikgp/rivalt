import PlacementCrossFrame
import PlaceShape

namespace Program.PlacementCrossFlag
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSerialized (slot)
open CollectRows (Book)
open PlacementCrossFrame (State Frame)
open Portfolio (Row)

variable {b : Book} {s t : SvmState} {keys : List Key} {xs : List Row}
    {flag : Bool} {m risk : Raw} {p a : Ptr} {i : Nat}

/-- Generation at offset 76 is deliberately excluded. A flat position with an
outstanding order or a funded reservation still counts as active. -/
def idle (m : Raw) (i : Nat) : Bool :=
  let j := 154+96*i
  Wire.read m.data (j+4) 8 == 0 && RiskWire.signed m.data (j+12) 16 == 0 &&
    RiskWire.signed m.data (j+28) 16 == 0 && RiskWire.signed m.data (j+44) 16 == 0 &&
    RiskWire.signed m.data (j+60) 16 == 0 && Wire.read m.data (j+84) 8 == 0 &&
    Wire.read m.data (j+92) 4 == 0

def blocked (m risk : Raw) (i : Nat) : Bool :=
  PlaceShape.bit risk.data 213 != 0 && !idle m i

theorem clear (data : BytesAt s p m.data) (size : m.data.length = 1698) (cap : i < 16) :
    PlacementMarkets.clear (slot p i) s = .ok (idle m i) s := by
  let j := 154+96*i
  have q := read64 data (j+4) (by unfold j;omega)
  have x := FundSigned.decode data (j+12) (by unfold j;omega)
  have y := FundSigned.decode data (j+28) (by unfold j;omega)
  have z := FundSigned.decode data (j+44) (by unfold j;omega)
  have w := FundSigned.decode data (j+60) (by unfold j;omega)
  have held := read64 data (j+84) (by unfold j;omega)
  have count := read32 data (j+92) (by unfold j;omega)
  rw [UInt64.ofNat_add,← UInt64.add_assoc] at q x y z w held count
  simp only [PlacementMarkets.clear,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,loadU32,rawLoadU32,
    WideOperation.zero,Pure.pure,SolanaM.pure,SvmStep.ok.injEq,and_true]
  apply Bool.eq_iff_iff.mpr
  unfold j at q x y z w held count
  unfold idle
  simp only [Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,← UInt64.toNat_inj,← UInt32.toNat_inj,
    UInt64.toNat_zero,UInt32.toNat_zero,← q,← x,← y,← z,← w,← held,← count,CollectLeg.signedZero]
  rfl

def restrict (ctx p a : Ptr) : SolanaM Unit := do
  if (← loadU8 a 213) != 0 then
    if !(← PlacementMarkets.clear p) then storeU64 ctx 16 1

theorem run (h : State b s keys xs flag) (hi : b.ctx.toNat+256 ≤ 0x400000000)
    (image : BytesAt s a risk.data) (width : risk.data.length = 243) (cap : i < 16) :
    ∃ t, restrict b.ctx (slot b.p i) a s = .ok () t ∧
      State b t keys xs (flag || blocked b.m risk i) ∧ Frame b s t 0 := by
  have read : loadU8 a 213 s = .ok (PlaceShape.bit risk.data 213) s := by
    have eq : s.mem (a+213) = PlaceShape.bit risk.data 213 := PlaceShape.byteAt image 213 (by omega)
    rw [← eq];rfl
  have skip : Frame b s s 0 := ⟨rfl,fun _ _ _ _ _ => rfl,rfl⟩
  rw [restrict,CollectSequence.bind read,blocked]
  by_cases status : (PlaceShape.bit risk.data 213 != 0) = true
  · rw [ite_eq_left status,CollectSequence.bind (clear h.site.margin h.site.size cap),status,
      Bool.true_and]
    cases z : idle b.m i with
    | true => exact ⟨s,rfl,by simpa using h,skip⟩
    | false =>
      obtain ⟨out,fr⟩ := PlacementCrossFrame.mark h hi
      exact ⟨_,rfl,by simpa using out,fr⟩
  · rw [ite_eq_right status,Bool.eq_false_iff.mpr status,Bool.false_and,Bool.or_false]
    exact ⟨s,rfl,h,skip⟩

end Program.PlacementCrossFlag
