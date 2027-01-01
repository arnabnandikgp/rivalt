import CancelSearch
import CancelSearchRule
import PlacementMarketMove

namespace Program.CancelSearchRead
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlaceIndex (market count start)
open CancelSearch (ptr seek)
open CancelSearchRule (binary)
open CollectSequence (bind)
variable {s : SvmState} {ma : Raw} {p base size i : Ptr} {wanted : UInt32}

def result (s : SvmState) : Option Nat → SvmStep Ptr
  | none => .err 6027 s
  | some j => .ok (UInt64.ofNat j) s

theorem slot (p i : Ptr) : ptr p i = PlacementMarketMove.slot p i.toNat := by
  rw [ptr,PlacementMarketMove.slot,PlacementInsert.ptr,UInt64.ofNat_toNat,UInt64.mul_comm i]

theorem offset (p : Ptr) (i : Nat) : ptr p (UInt64.ofNat i) = PlacementMarketMove.slot p i := by
  rw [ptr,PlacementMarketMove.slot,PlacementInsert.ptr,UInt64.mul_comm (UInt64.ofNat i)]

variable (im : BytesAt s p ma.data) (wide : 1690 ≤ ma.data.length)
include im wide

theorem idAt (small : i.toNat < 16) :
    (s.readU32 (ptr p i)).toNat = market ma i.toNat := by
  rw [ptr,PlaceIndex.address]
  exact read32 im _ (by unfold start;omega)

theorem run (room : base.toNat+size.toNat ≤ 16) :
    seek p wanted base size s = result s (binary ma wanted.toNat base.toNat size.toNat) := by
  induction size using WellFounded.induction (measure UInt64.toNat).wf generalizing base with
  | h size ih =>
    rw [seek,binary]
    by_cases more : 1 < size
    · have large : 1 < size.toNat := UInt64.lt_iff_toNat_lt.mp more
      have half : (size/2).toNat = size.toNat/2 := UInt64.toNat_div ..
      have sub : (size-size/2).toNat = size.toNat-size.toNat/2 := by
        rw [UInt64.toNat_sub_of_le _ _ (UInt64.le_iff_toNat_le.mpr (by omega)),half]
      have mid : (base+size/2).toNat = base.toNat+size.toNat/2 := by
        rw [u64_add_toNat_noWrap (by omega),half]
      have smaller : (measure UInt64.toNat).rel (size-size/2) size := by
        change (size-size/2).toNat < size.toNat
        omega
      have cmp : wanted < s.readU32 (ptr p (base+size/2)) ↔
          wanted.toNat < market ma (base.toNat+size.toNat/2) := by
        rw [UInt32.lt_iff_toNat_lt,idAt im wide (by omega),mid]
      rw [dite_eq_left more,dite_eq_left large,bind (RouteRule.intLoad ..),UInt64.add_zero]
      dsimp only
      split
      · next left =>
        rw [ite_eq_left (cmp.mp left),ih _ smaller (base := base) (by omega),sub]
      · next right =>
        rw [ite_eq_right (mt cmp.mpr right),ih _ smaller (base := base+size/2) (by omega),sub,mid]
    · have small : ¬1 < size.toNat := fun h => more (UInt64.lt_iff_toNat_lt.mpr h)
      rw [dite_eq_right more,dite_eq_right small]
      by_cases zero : size = 0
      · subst size
        rw [UInt64.toNat_zero,ite_eq_left rfl]
        rfl
      · have nonzero : size.toNat ≠ 0 := fun eq => zero (UInt64.toNat_inj.mp eq)
        have ok : SolanaM.require (size != 0) 6027 s = .ok () s :=
          (require_ok_iff ..).mpr ⟨bne_iff_ne.mpr zero,rfl⟩
        rw [ite_eq_right nonzero,bind ok,bind (RouteRule.intLoad ..),UInt64.add_zero]
        simp only [SolanaM.require,beq_iff_eq,← UInt32.toNat_inj,idAt im wide (i := base) (by omega)]
        split <;> simp only [result,UInt64.ofNat_toNat] <;> rfl

end Program.CancelSearchRead
