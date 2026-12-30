import LaneEndCharge

namespace Program.LaneEndRebase
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open Governance (asBytes)
open AccountView (dataPtr keyPtr)
open LaneEndFrame LaneEndAdvance LaneEndTailKeys LaneEndFunding
open LaneEndCredit (Ledger limit pay)
open LaneEndCarryTail (base)
open LaneEndRule (State settle withdrawable)
variable {m b l p q r : Ptr} {budget row cash : Raw} {d : Loc} {x y : State}
    {v w : SvmState} {paid old : Ledger} {k : Bool} {value : Nat}

variable (h : Setup s b m l p d ma lane pos)
    (im : Input s b d budget ma lane pos)
    (extra : At s r 100 row)
    (eff : LaneEndPaid.Effect s t d.m q ma cash value paid)
    (depth : t.stackSp = s.stackSp) (beyond : d.p.toNat+157 ≤ q.toNat)

include eff
theorem kept {a : Ptr} {ys : Bytes} (view : BytesAt s a ys)
    (margin : a.toNat+ys.length ≤ d.m.toNat ∨ d.m.toNat+1698 ≤ a.toNat)
    (ledger : a.toNat+ys.length ≤ q.toNat ∨ q.toNat+76 ≤ a.toNat) :
    BytesAt t a ys := by
  refine ⟨view.fits,?_⟩
  intro i hi
  have bound := view.fits
  have off : (a+UInt64.ofNat i).toNat = a.toNat+i := u64_add_ofNat_toNat_noWrap (by omega)
  rw [eff.outside _ (by unfold inSpanNat;omega) (by unfold inSpanNat;omega),view.data]

include extra in
theorem residual (afterPos : d.p.toNat+157 ≤ r.toNat)
    (apart : r.toNat+100 ≤ q.toNat ∨ q.toNat+76 ≤ r.toNat) : At t r 100 row := by
  have first := d.first
  have second := d.second
  exact ⟨kept eff extra.image (.inr (by omega)) (by rw [extra.size];exact apart),extra.size⟩

include beyond
include h depth in
theorem keys : Setup t b m l p d ma lane pos := by
  have first := d.first
  have second := d.second
  have a := h.maHi
  have c := h.laneLo
  have e := h.laneHi
  have z := h.posLo
  have endAt := h.posHi
  exact ⟨depth ▸ h.room,depth ▸ h.under,depth ▸ h.aligned,depth ▸ h.high,
    h.owner,h.book,h.isolate,h.linked,
    kept eff h.marginKey (.inl (by rw [asBytes,width];omega)) (.inl (by rw [asBytes,width];omega)),
    kept eff h.laneKey (.inr c) (.inl (by rw [asBytes,width];omega)),
    kept eff h.posKey (.inr (by omega)) (.inl (by rw [asBytes,width];omega)),
    h.maLo,a,c,e,z,endAt⟩

include im in
theorem images (amount : value = LaneEndMoney.credit (base budget ma lane pos row old).money) :
    Input t b d budget (credited ma (base budget ma lane pos row old).money) lane pos := by
  have first := d.first
  have second := d.second
  have prior := im.prior
  have ms := im.margin.size
  refine ⟨prior,
    ⟨kept eff im.allocation.image (.inl (by rw [im.allocation.size];omega))
      (.inl (by rw [im.allocation.size];omega)),im.allocation.size⟩,
    ⟨?_,by rw [credited,LaneEndField.len (by omega),ms]⟩,
    ⟨kept eff im.book.image (.inr first) (.inl (by rw [im.book.size];omega)),im.book.size⟩,
    ⟨kept eff im.position.image (.inr (by omega)) (.inl (by rw [im.position.size];omega)),
      im.position.size⟩⟩
  rw [credited,← amount]
  exact eff.margin

end Program.LaneEndRebase
