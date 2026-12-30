import LaneEndFinish

namespace Program.LaneEndTailKeys
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open LaneEndRule Governance
variable {budget : Raw} {y : State} {prior seq : Nat} {ledger : LaneEndCredit.Ledger} {k : Bool}
    (ok : settle (initial budget ma lane pos prior seq ledger) k = some y)
open FundBuffer LaneEndBudgetFields LaneEndField
variable {m l p b : Ptr}
open LaneEndFrame LaneEndAdvance LaneEndFunding LaneEndTransition
open AccountView (dataPtr keyPtr)
variable {d : Loc} {before : LaneEndMoney.Money} {paid : LaneEndCredit.Ledger}

structure Setup (s : SvmState) (b m l p : Ptr) (d : Loc) (ma lane pos : Raw) : Prop where
  room : 464 < s.stackSp.toNat
  under : s.stackSp.toNat ≤ ACC_MEM_LO.toNat
  aligned : s.stackSp.toNat % 8 = 0
  high : s.stackSp.toNat ≤ b.toNat
  owner : d.m = dataPtr m
  book : d.l = dataPtr l
  isolate : d.p = dataPtr p
  linked : key lane 46 = pos.account.key
  marginKey : BytesAt s (keyPtr m) (asBytes ma.account.key)
  laneKey : BytesAt s (keyPtr l) (asBytes lane.account.key)
  posKey : BytesAt s (keyPtr p) (asBytes pos.account.key)
  maLo : b.toNat+76 ≤ (keyPtr m).toNat
  maHi : (keyPtr m).toNat+32 ≤ d.m.toNat
  laneLo : d.m.toNat+1698 ≤ (keyPtr l).toNat
  laneHi : (keyPtr l).toNat+32 ≤ d.l.toNat
  posLo : d.l.toNat+191 ≤ (keyPtr p).toNat
  posHi : (keyPtr p).toNat+32 ≤ d.p.toNat

theorem keyAfter {q : Ptr} {a : Raw} {x z v w : Raw} (out : Effect s t b d x z v w)
    (im : BytesAt s q (asBytes a.account.key)) (low : t.stackSp.toNat ≤ b.toNat)
    (apart : b.toNat+76 ≤ q.toNat ∧
      (q.toNat+32 ≤ d.m.toNat ∨ d.m.toNat+1698 ≤ q.toNat) ∧
      (q.toNat+32 ≤ d.l.toNat ∨ d.l.toNat+191 ≤ q.toNat) ∧ q.toNat+32 ≤ d.p.toNat) :
    Source t q (asBytes a.account.key) := by
  refine ⟨⟨im.fits,?_⟩,by omega⟩
  intro i hi
  have bound := im.fits
  rw [asBytes,width] at hi bound
  have off : (q+UInt64.ofNat i).toNat = q.toNat+i := u64_add_ofNat_toNat_noWrap (by omega)
  rw [out.outside _ (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)
    (by unfold inSpanNat;omega) (by unfold inSpanNat;omega),im.data]

variable (h : Setup s b m l p d ma lane pos)
include h in
theorem ready (fund : Funded ma pos before paid)
    (start : Input s b d budget (credited ma before) lane (drained pos))
    (run : transition b d k s = .ok () t)
    (out : Effect s t b d (writeBudget budget y) (writeMargin ma y) (writeLane lane y) (writePos pos y)) :
    LaneEndLogInput.Ready t b m l p budget ma lane pos y := by
  have eq := LaneEndLevel.silent _ _ _ run
  have low : t.stackSp.toNat ≤ b.toNat := eq ▸ h.high
  have f := d.first
  have g := d.second
  have bs := start.prior
  have a := h.maLo
  have c := h.maHi
  have e := h.laneLo
  have i := h.laneHi
  have j := h.posLo
  have z := h.posHi
  have distinct : m ≠ p := by
    intro same
    have wrong : d.m = d.p := by rw [h.owner,h.isolate,same]
    rw [wrong] at f
    omega
  refine ⟨eq ▸ h.room,eq ▸ h.under,eq ▸ h.aligned,distinct,h.linked,start.allocation.size,
    fund.margin,start.book.size,fund.position,out.margin.size,out.book.size,
    keyAfter out h.marginKey low (by omega),keyAfter out h.laneKey low (by omega),
    keyAfter out h.posKey low (by omega),⟨out.allocation,low⟩,?_,?_,?_⟩
  · rw [← h.owner];exact ⟨out.margin.image,by omega⟩
  · rw [← h.book];exact ⟨out.book.image,by omega⟩
  · rw [← h.isolate];exact ⟨out.position.image,by omega⟩

end Program.LaneEndTailKeys
