import LaneEndCarryLog

namespace Program.LaneEndCarryBridge
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open LaneEndCredit LaneEndField LaneEndFrame LaneEndCounter
variable {m p r prior f n atoms rest : Ptr} {row : Raw}
open LaneEndPrior LaneEndFunding LaneEndResidualWrites
open AccountView (dataPtr keyPtr)
open Governance FundBuffer LaneEndRule
variable {a : Ptr} {x : State} {paid : Ledger} {k : Bool}
open LaneEndTailKeys LaneEndAdvance LaneEndCarry LaneEndCarryLog
variable {b l : Ptr} {budget : Raw} {d : Loc} {v : Nat} {event : Bytes}
    (h : Setup s b m l p d ma lane pos)
    (pre : Input s b d budget (credited ma x.money) lane pos)
    (size : ma.data.length = 1698)
    (extra : At s r 100 row) (apart : d.p.toNat+157 ≤ r.toNat)
    (space : 680 < s.stackSp.toNat)

include h apart

theorem carryInput (pre : Input s b d budget (credited ma x.money) lane pos)
    (size : ma.data.length = 1698) (extra : At s r 100 row) :
    Ready s m p r ma pos row x := by
  have hi := h.high
  have first := d.first
  have second := d.second
  have prior := pre.prior
  have key := h.maLo
  have header := h.posLo
  have room := h.room
  have before : d.m.toNat+1698 ≤ (keyPtr p).toNat := by omega
  have own := h.maHi
  have posHi := h.posHi
  rw [h.owner] at before own
  rw [h.isolate] at posHi apart
  refine ⟨size,?_,⟨h.marginKey,by omega⟩,⟨h.posKey,by omega⟩,?_,extra,apart,by omega,?_,own,before,posHi⟩
  · rw [← h.owner]
    exact ⟨pre.margin.image,by omega⟩
  · rw [← h.isolate];exact pre.position
  · rw [← h.isolate];omega

theorem beforePosition {q : Ptr} {xs : Bytes} (log : Commit s t p r pos row v event)
    (im : BytesAt s q xs) (low : b.toNat ≤ q.toNat) (high : q.toNat+xs.length ≤ d.p.toNat) :
    BytesAt t q xs := by
  have above := h.high
  refine ⟨im.fits,?_⟩
  intro i hi
  have bound := im.fits
  have off : (q+UInt64.ofNat i).toNat = q.toNat+i := u64_add_ofNat_toNat_noWrap (by omega)
  rw [log.outside _ (by omega) (by rw [← h.isolate];unfold inSpanNat;omega)
    (by unfold inSpanNat;omega),im.data]

include pre

theorem images (log : Commit s t p r pos row v event) :
    Input t b d budget (credited ma x.money) lane (drained pos) := by
  have first := d.first
  have second := d.second
  have prior := pre.prior
  refine ⟨prior,
    ⟨beforePosition h apart log pre.allocation.image (Nat.le_refl _) (by rw [pre.allocation.size];omega),
      pre.allocation.size⟩,
    ⟨beforePosition h apart log pre.margin.image (by omega) (by rw [pre.margin.size];omega),pre.margin.size⟩,
    ⟨beforePosition h apart log pre.book.image (by omega) (by rw [pre.book.size];omega),pre.book.size⟩,?_⟩
  rw [h.isolate]
  exact log.position

include space in
theorem setup (log : Commit s t p r pos row v event) : Setup t b m l p d ma lane pos := by
  have lev := log.level
  have upper := h.under
  have align := h.aligned
  have high := h.high
  have first := d.first
  have second := d.second
  have prior := pre.prior
  have a := h.maLo
  have c := h.maHi
  have e := h.laneLo
  have i := h.laneHi
  have j := h.posLo
  have z := h.posHi
  exact ⟨by omega,by omega,by omega,by omega,h.owner,h.book,h.isolate,h.linked,
    beforePosition h apart log h.marginKey (by omega) (by rw [asBytes,width];omega),
    beforePosition h apart log h.laneKey (by omega) (by rw [asBytes,width];omega),
    beforePosition h apart log h.posKey (by omega) (by rw [asBytes,width];omega),a,c,e,i,j,z⟩

end Program.LaneEndCarryBridge
