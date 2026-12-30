import MakerShapeRead

namespace Program.MakerShapeFull
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerShape
variable {x : Bytes} {k i base count : Nat} {s t : SvmState}
    {p first stop amount slope previous index size lastPrice : Ptr}

open MakerRegionInput MakerShapeRead MakerLadderStep

abbrev bid (s : SvmState) (p : Ptr) := MakerCurve.ladder (p+45) (s.readU8 (p+43)).toUInt64
abbrev ask (s : SvmState) (p : Ptr) := MakerCurve.ladder (p+237) (s.readU8 (p+44)).toUInt64

theorem runShape :
    MakerCurve.validate p s = (do
      SolanaM.require (test s p) 6004
      bid s p
      ask s p : SolanaM Unit) s := by
  have mode : loadU8 p 0 s = .ok (s.readU8 p) s := by
    simp only [loadU8,rawLoadU8,UInt64.add_zero]
  rw [MakerCurve.validate,MakerClock.bind mode]
  rfl

theorem both {op next : SolanaM Unit} {P Q : Prop}
    (left : Checked s (op s) P) (right : Checked s (next s) Q) :
    Checked s ((op >>= fun _ => next) s) (P ∧ Q) := by
  rcases left with ⟨yes,ok⟩ | ⟨no,err⟩
  · rw [MakerClock.bind ok]
    exact right.imp (fun h => ⟨⟨yes,h.1⟩,h.2⟩) (fun h => ⟨fun a => h.1 a.2,h.2⟩)
  · refine .inr ⟨fun good => no good.1,?_⟩
    simp only [Bind.bind,SolanaM.bind,err]

theorem complete (im : BytesAt s p x) (width : k+429 ≤ x.length) :
    Checked s (MakerCurve.validate (ptr p k) s) (Valid x k) := by
  have head : Checked s (SolanaM.require (test s (ptr p k)) 6004 s) (Basic x k) := by
    rw [← MakerShapeRead.guard im width]
    cases test s (ptr p k)
    · exact .inr ⟨by decide,rfl⟩
    · exact .inl ⟨rfl,rfl⟩
  have left := MakerLadder.complete (k := k+45) im (by omega)
    (s.readU8 (ptr p k+43)).toUInt64
  have right := MakerLadder.complete (k := k+237) im (by omega)
    (s.readU8 (ptr p k+44)).toUInt64
  have b : (s.readU8 (ptr p k+43)).toNat = Wire.read x (k+43) 1 := by
    rw [show ptr p k+43 = ptr p (k+43) from shift p k 43];exact byteAt im _ (by omega)
  have a : (s.readU8 (ptr p k+44)).toNat = Wire.read x (k+44) 1 := by
    rw [show ptr p k+44 = ptr p (k+44) from shift p k 44];exact byteAt im _ (by omega)
  rw [UInt8.toNat_toUInt64,b,← shift] at left
  rw [UInt8.toNat_toUInt64,a,← shift] at right
  have combine := both head (both left right)
  rw [runShape]
  simp only [Basic,and_assoc] at combine
  simp only [Valid,width,true_and,and_assoc]
  exact combine

end Program.MakerShapeFull
