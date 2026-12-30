import LaneCashCellCheck

namespace Program.LaneCashCellCopy
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind)
open GovernInput (Frame)
open TickCell (Room)
open OwnerBytes (afterCopy)
variable {s t v : SvmState} {p b : Ptr}

def reserve (p : Ptr) : SolanaM Ptr := do
  let b ← stackAlloc 64
  memcpy b p 60
  return b

structure Prepared (s t : SvmState) (p b : Ptr) : Prop where
  frame : Frame s t 64
  address : t.stackSp = b
  generation : t.readU64 (b+4) = s.readU64 (p+4)

theorem generation (s : SvmState) (dst src : Ptr) (fit : dst.toNat+60 ≤ 2^64)
    (cap : src.toNat+60 ≤ 2^64) :
    (afterCopy s dst src 60).readU64 (dst+4) = s.readU64 (src+4) := by
  have im : BytesAt s src (BankWire.bytes s src 60) := BankWire.image cap
  have dstIm : BytesAt (afterCopy s dst src 60) dst (BankWire.bytes s src 60) := by
    refine ⟨by rw [BankWire.length];exact fit,?_⟩
    intro i lt
    exact (OwnerBytes.inside s dst src 60 i (by rw [BankWire.length] at lt;exact lt)).trans
      (im.data i lt)
  exact UInt64.toNat_inj.mp ((read64 dstIm 4 (by rw [BankWire.length];decide)).trans
    (read64 im 4 (by rw [BankWire.length];decide)).symm)

theorem run (room : Room s p 128) :
    ∃ b t, reserve p s = .ok b t ∧ Prepared s t p b := by
  let b := s.stackSp-64
  let v := {s with stackSp := b}
  obtain ⟨free,low,cap⟩ := room
  have depth : b.toNat+64 = s.stackSp.toNat := TickBacking.stack s 64 (by omega)
  have n : (60:Ptr).toNat = 60 := rfl
  have span : OwnerBytes.Span b p 60 := ⟨by omega,cap,.inl (by omega)⟩
  have cp := OwnerBytes.copyStep v b p 60 span
  refine ⟨b,afterCopy v b p 60,?_,⟨depth,?_,rfl⟩,rfl,generation v b p (by omega) cap⟩
  · rw [reserve,bind (show stackAlloc 64 s = .ok b v by rfl),bind cp];rfl
  · intro j ge
    exact OwnerBytes.outside v b p 60 span j (by unfold inSpanNat;omega)

end Program.LaneCashCellCopy
