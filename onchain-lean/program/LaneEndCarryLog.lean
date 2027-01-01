import LaneEndCarry

namespace Program.LaneEndCarryLog
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open LaneEndCredit LaneEndField LaneEndFrame LaneEndCounter
variable {m p r prior f n atoms rest : Ptr} {row : Raw}
open LaneEndPrior LaneEndFunding LaneEndResidualWrites
open AccountView (dataPtr keyPtr)
open Governance FundBuffer LaneEndRule
variable {a : Ptr} {x : State} {paid : Ledger} {k : Bool}
open LaneEndCarry

structure Ready (s : SvmState) (m p r : Ptr) (ma pos row : Raw) (x : State) : Prop where
  ms : ma.data.length = 1698
  cash : Source s (dataPtr m) (credited ma x.money).data
  marginKey : Source s (keyPtr m) (asBytes ma.account.key)
  posKey : Source s (keyPtr p) (asBytes pos.account.key)
  position : At s (dataPtr p) 157 pos
  residual : At s r 100 row
  apart : (dataPtr p).toNat+157 ≤ r.toNat
  room : 216 ≤ s.stackSp.toNat
  high : s.stackSp.toNat ≤ (dataPtr p).toNat
  owner : (keyPtr m).toNat+32 ≤ (dataPtr m).toNat
  before : (dataPtr m).toNat+1698 ≤ (keyPtr p).toNat
  header : (keyPtr p).toNat+32 ≤ (dataPtr p).toNat

variable (h : Ready s m p r ma pos row x) (tms : Terms row x f prior)

theorem before {q : Ptr} {xs : Bytes} (im : Source s q xs)
    (change : Effect s t (dataPtr p) r pos row rest.toNat)
    (low : q.toNat+xs.length ≤ (dataPtr p).toNat) (high : (dataPtr p).toNat+157 ≤ r.toNat) :
    Source t q xs := by
  refine ⟨⟨im.image.fits,?_⟩,change.depth ▸ im.above⟩
  intro i hi
  have bound := im.image.fits
  have off : (q+UInt64.ofNat i).toNat = q.toNat+i := u64_add_ofNat_toNat_noWrap (by omega)
  rw [change.outside _ (by unfold inSpanNat;omega) (by unfold inSpanNat;omega),im.image.data]

include h in
theorem inputs (change : Effect s t (dataPtr p) r pos row rest.toNat) :
    LaneEndReleaseLog.Inputs t m p r (credited ma x.money) pos (output row rest.toNat) := by
  have a := h.owner
  have b := h.before
  have c := h.header
  have high := h.high
  have endAt := h.apart
  have ms := h.ms
  have sz : (credited ma x.money).data.length = 1698 := by rw [credited,LaneEndField.len (by omega),ms]
  exact ⟨before h.cash change (by omega) endAt,
    before h.marginKey change (by rw [asBytes,width];omega) endAt,
    before h.posKey change (by rw [asBytes,width];omega) endAt,
    ⟨change.residual.image,by rw [change.depth];omega⟩,sz,change.residual.size,change.depth ▸ h.room⟩

structure Commit (s t : SvmState) (p r : Ptr) (pos row : Raw) (v : Nat) (event : Bytes) : Prop where
  position : At t (dataPtr p) 157 (drained pos)
  residual : At t r 100 (output row v)
  outside : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat → ¬inSpanNat (dataPtr p) 157 j →
    ¬inSpanNat r 100 j → t.mem j = s.mem j
  trace : traceOf t = traceOf (OwnerTriple.logged s [event])
  level : t.stackSp.toNat+216 = s.stackSp.toNat

include h tms

theorem committed (yes : fits row 92) (countOk : count n (amount f prior) = true)
    (k : Bool) (paid : Ledger) :
    ∃ t, finalize m p r f prior n s = .ok () t ∧
      Commit s t p r pos row (result x k paid).money.prior
        (LaneEndEvents.residual ma pos x (result x k paid)) := by
  have valid : read row.data 76 16 < unit := tms.saved ▸ tms.valid
  obtain ⟨v,op,out⟩ := written h.position h.residual h.apart valid yes (remainder f prior)
  obtain ⟨t,logged,log⟩ := LaneEndReleaseLog.run (inputs h out) f prior (amount f prior)
  rw [event tms h.ms h.residual.size yes k paid] at log
  have dep := LaneEndReleaseLog.depth logged
  have room := h.room
  have apart := h.apart
  have high := h.high
  have kept : OwnerScratch.Below v t t.stackSp := ⟨rfl,log.keep⟩
  have chk : SolanaM.require (count n (amount f prior)) 6028 v = .ok () v := by rw [countOk];rfl
  rw [← (calculated (k:=k) (paid:=paid) tms).2.1]
  refine ⟨t,?_,⟨OwnerScratch.keepInput out.position.image (by rw [out.depth];exact high) kept,out.position.size⟩,
    ⟨OwnerScratch.keepInput out.residual.image (by rw [out.depth];omega) kept,out.residual.size⟩,?_,
    log.trace.trans (OwnerEmit.loggedTrace _ out.quiet),?_⟩
  · rw [finalize,MakerClock.bind op,MakerClock.bind chk]
    exact logged
  · intro j above np nr
    exact (log.keep _ (by rw [out.depth];exact above)).trans (out.outside _ np nr)
  · rw [dep,out.depth,u64_sub_toNat_noWrap (by change 216 ≤ _;omega),show (216:Ptr).toNat = 216 by rfl]
    omega

theorem refused (bad : ¬ (fits row 92 ∧ count n (amount f prior) = true)) :
    ∃ code t, finalize m p r f prior n s = .err code t ∧
      ((¬fits row 92 ∧ code = 6010 ∧ t = s) ∨
        (fits row 92 ∧ count n (amount f prior) = false ∧ code = 6028 ∧
          Effect s t (dataPtr p) r pos row (remainder f prior).toNat)) ∧
      traceOf t = traceOf s ∧ OwnerReceipt.visible s (.err code t) = s := by
  by_cases yes : fits row 92
  · have no : count n (amount f prior) = false := Bool.eq_false_iff.mpr (fun a => bad ⟨yes,a⟩)
    obtain ⟨u,op,out⟩ := written h.position h.residual h.apart (tms.saved ▸ tms.valid)
      yes (remainder f prior)
    refine ⟨6028,u,?_,.inr ⟨yes,no,rfl,out⟩,out.quiet,rfl⟩
    rw [finalize,MakerClock.bind op,no]
    rfl
  · refine ⟨6010,s,?_,.inl ⟨yes,rfl,rfl⟩,rfl,rfl⟩
    unfold finalize
    exact LaneEndCounter.fail (exhausted h.residual yes) _

theorem decision :
    (∃ t, finalize m p r f prior n s = .ok () t) ↔
      x.money.residualSeq+1 < 2^64 ∧ n.toNat = (if LaneEndMoney.credit x.money = 0 then 1 else 3) := by
  rw [← tms.seq,← LaneEndCarry.length tms]
  by_cases yes : fits row 92 ∧ count n (amount f prior) = true
  · obtain ⟨t,ok,_⟩ := committed h tms yes.1 yes.2 false x.money.ledger
    exact ⟨fun _ => yes,fun _ => ⟨_,ok⟩⟩
  · obtain ⟨c,t,no,_⟩ := refused h tms yes
    rw [no]
    exact ⟨by rintro ⟨_,e⟩;contradiction,fun a => (yes a).elim⟩

end Program.LaneEndCarryLog
