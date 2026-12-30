import ReleaseAttempt
import CollectRowFinal

namespace Program.ReleaseSlot
open LeanSVM LeanSVM.Verify Venue Wire CashWire Governance OwnerImage Portfolio CollectProgress FundBuffer

/-! A pure offset adapter for the existing collection event lemma.
Only bytes at and after offset 53 come from memory. The padding is
never read from the position or any neighboring account. -/
def view (p : Raw) := {p with data := Creation.zeros 154 ++ p.data.drop 53}

def settledPosition (p : Raw) (x : Row) := {p with data := put p.data 81 (CollectCopy.body x)}

variable {p : Raw} {s : SvmState} {pp r : Ptr} {x : Row}

theorem tail (p : Raw) : (view p).data.drop 154 = p.data.drop 53 :=
  List.drop_left' (by simp [Creation.zeros])

theorem field (p : Raw) (i n : Nat) :
    read (view p).data (154+i) n = read p.data (53+i) n := by
  rw [Wire.read,Wire.read,← List.drop_drop,tail,← List.drop_drop]

theorem leg (p : Raw) :
    RiskWire.marketAt (view p) 0 = UInt32.ofNat (read p.data 53 4) ∧
    RiskWire.readLeg (view p) 0 = Venue.Release.leg p := by
  have part (i : Nat) (n : Nat) : RiskWire.signed (view p).data (154+i) n =
      RiskWire.signed p.data (53+i) n := by rw [RiskWire.signed,RiskWire.signed,field]
  exact ⟨congrArg UInt32.ofNat (field p 0 4),by
    simp only [RiskWire.readLeg,Venue.Release.leg,Nat.mul_zero,Nat.add_zero,part]⟩

theorem source (im : BytesAt s pp p.data) (above : s.stackSp.toNat ≤ pp.toNat)
    (size : p.data.length = 157) :
    Source s (pp+53) ((view p).data.drop (154+96*0)) ∧ 154+96*0+76 ≤ (view p).data.length := by
  have hi := im.fits
  have pos : (pp+53).toNat = pp.toNat+53 := u64_add_ofNat_toNat_noWrap (k := 53) (by omega)
  rw [Nat.mul_zero,Nat.add_zero,tail]
  refine ⟨⟨⟨by rw [List.length_drop];omega,?_⟩,by omega⟩,by simp [view,Creation.zeros,size]⟩
  intro i h
  rw [List.getElem_drop,UInt64.add_assoc,show (53:Ptr) = UInt64.ofNat 53 by rfl,
    ← UInt64.ofNat_add,im.data]

theorem copied (im : BytesAt s pp p.data) (size : p.data.length = 157)
    (data : BytesAt s r (CollectCopy.body x)) (sep : r.toNat+48 ≤ pp.toNat) :
    ∃ t, memcpy (pp+53+28) r 48 s = .ok () t ∧
      StoreImage.Updated s t pp (settledPosition p x).data ∧ t.stackSp = s.stackSp := by
  have len : (CollectCopy.body x).length = 48 := by simp [CollectCopy.body,Cross.enc,width]
  obtain ⟨op,out⟩ := CreateStore.copy im data 81 48 len (by decide)
    (by change 81+48 ≤ _;omega) (.inr (by omega))
  rw [UInt64.add_assoc,show (53:Ptr)+28 = 81 by decide]
  exact ⟨_,op,out,rfl⟩

theorem size (sz : p.data.length = 157) (x : Row) :
    (settledPosition p x).data.length = 157 :=
  (overwrite _ (CollectCopy.body x) 81 (by simp [CollectCopy.body,Cross.enc,width,sz])).1.trans sz

theorem host (sz : p.data.length = 157) (x : Row) (left : Ptr) :
    (ReleasePayStore.position (settledPosition p x) left).data =
      put (write64 p.data 45 left) 81 (CollectCopy.body x) := by
  exact (OwnerDual.reversePut p.data (encode 8 left.toNat) (CollectCopy.body x) 45 81
    (by rw [width];decide) (by simp [CollectCopy.body,Cross.enc,width,sz])).symm

end Program.ReleaseSlot
