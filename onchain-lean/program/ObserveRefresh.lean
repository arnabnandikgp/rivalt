import ObservePublish
import ObserveAccess

namespace Program.ObserveRefresh
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents ObserveTime ObservePublish

/-! Validation, clock, price decision, checked sequence, output and log
for both refresh instructions. The lookup is an external operation. -/

structure Linked (s : SvmState) (mp sp ap feed clock : Ptr) (e : Env) (lookup : Derive)
    (m st a f : Raw) : Prop where
  feedData : ObserveFeed.Linked s mp feed m f lookup
  state : BytesAt s sp st.data
  snap : BytesAt s ap a.data
  ss : st.data.length = 51
  sz : a.data.length = 243
  layout : ObserveWrite.Layout mp sp ap feed
  above : s.stackSp.toNat ≤ clock.toNat
  marketHigh : clock.toNat+40 ≤ mp.toNat
  stateHigh : clock.toNat+40 ≤ sp.toNat
  place : Place clock
  room : 280 ≤ s.stackSp.toNat
  slot : s.slot.toNat = e.clock.slot
  now : s.unixTimestamp.toBitVec.toInt = e.clock.time

variable {s t u : SvmState} {mp sp ap feed clock : Ptr} {e : Env} {lookup : Derive} {m st a f : Raw}

theorem inputs (h : Linked s mp sp ap feed clock e lookup m st a f) (frame : GovernInput.Frame s t 96)
    (stamp : Reading t u clock e.clock) :
    ObserveApprove.Inputs u mp sp ap feed clock m st a f e.clock ∧
    BytesAt u (AccountView.keyPtr feed) (asBytes f.account.key) := by
  have above := h.above
  have hi := h.stateHigh
  have l := h.layout.state
  have k := h.layout.key
  have d := h.layout.data
  have im := h.feedData.image
  have keep {p : Ptr} {xs : Bytes} (b : BytesAt s p xs) (high : clock.toNat+40 ≤ p.toNat) :
      BytesAt u p xs := image stamp (OwnerScratch.keepInput b (by omega) (GovernInput.below frame)) high
  have address := keep im.info.address.bytes (by omega)
  exact ⟨⟨keep im.market h.marketHigh,keep h.state hi,keep h.snap (by omega),
    keep im.data (by omega),address.data,im.ms,h.ss,h.sz,im.fs,stamp.data.slot,stamp.data.now⟩,address⟩

theorem host (e : Env) (lookup : Derive) (m st a f r : Raw) (ev : Bytes) :
    Observation.refresh e ObserveFeed.oracle lookup m st a f = some (r,ev) ↔
    ObserveFeed.Trusted lookup m f ∧ Observation.approve e.clock a m st f ∧
      ∃ seq, Transfer.next (word a 230) = some seq ∧ Observation.projected a m st f seq = r ∧
        Observation.event e.clock.slot a m st f seq = ev := by
  simp [Observation.refresh,guard,Option.bind_eq_some_iff,ObserveFeed.Trusted,ObserveFeed.Identified,
    ObserveFeed.tag,ObserveFeed.seeds,and_assoc]

theorem nonnegative {r : Raw} {ev : Bytes}
    (ok : Observation.refresh e ObserveFeed.oracle lookup m st a f = some (r,ev)) :
    0 ≤ e.clock.time := by
  have pub := ((ObserveApprove.allowed ..).mp ((host ..).mp ok).2.1).2.1.1
  obtain ⟨_,_,lo,hi,_⟩ := (Observation.fresh_iff ..).mp pub
  exact Int.le_trans lo hi

theorem parts (mp sp ap feed clock : Ptr) :
    Observe.refresh mp sp ap feed clock = (do
      Observe.feedAccount mp feed
      Owner.check ((← getClock clock) == 0)
      Observe.approve mp sp ap feed clock
      publish mp sp ap feed clock) := by
  simp only [publish,ObserveProject.save,GovernRole.assoc]
  rfl

theorem run (h : Linked s mp sp ap feed clock e lookup m st a f) (post : SvmState) :
    Observe.refresh mp sp ap feed clock s = .ok () post ↔
      ∃ t, Observe.feedAccount mp feed s = .ok () t ∧ Observation.approve e.clock a m st f ∧
        publish mp sp ap feed clock (stamp t clock) = .ok () post := by
  rw [parts]
  simp only [bind_ok_iff,OwnerContext.one]
  apply exists_congr
  intro t
  apply and_congr_right
  intro ok
  have frame := (ObserveFeed.decision h.feedData).frame _ ok
  have slot := h.slot
  have now := h.now
  have trace := frame.trace
  simp only [traceOf,Prod.mk.injEq] at trace
  obtain ⟨call,reading⟩ := read h.place (trace.2.1 ▸ slot : t.slot.toNat = e.clock.slot)
    (by rw [trace.1,now])
  have test := ObserveApprove.approve (inputs h frame reading).1
  simp [call,Owner.check,require_ok_iff]
  constructor
  · rintro ⟨_,_,⟨rfl,rfl⟩,_,⟨_,rfl⟩,v,guard,last⟩
    obtain ⟨yes,rfl⟩ := (test v).mp guard
    exact ⟨yes,last⟩
  · rintro ⟨yes,last⟩
    exact ⟨0,_,⟨rfl,rfl⟩,_,⟨rfl,rfl⟩,_,(test _).mpr ⟨yes,rfl⟩,last⟩

theorem reading (h : Linked s mp sp ap feed clock e lookup m st a f)
    (frame : GovernInput.Frame s t 96) : Reading t (stamp t clock) clock e.clock := by
  have tr := frame.trace
  simp only [traceOf,Prod.mk.injEq] at tr
  exact (read h.place (by rw [tr.2.1,h.slot]) (by rw [tr.1,h.now])).2

theorem complete (h : Linked s mp sp ap feed clock e lookup m st a f)
    (id : field a 75 4 = field m 42 4) {r : Raw} {ev : Bytes}
    (decision : Observation.refresh e ObserveFeed.oracle lookup m st a f = some (r,ev)) :
    ∃ post, Observe.refresh mp sp ap feed clock s = .ok () post ∧
      Effect s post ap clock e.clock r ev := by
  obtain ⟨trusted,yes,seq,next,rfl,rfl⟩ := (host ..).mp decision
  have rule := ObserveFeed.decision h.feedData
  obtain ⟨v,ok⟩ := rule.iff.mpr trusted
  have frame := rule.frame _ ok
  have clk := reading h frame
  obtain ⟨im,key⟩ := inputs h frame clk
  have level := frame.level
  have above := h.above
  have size := h.room
  have high := h.stateHigh
  have order := h.layout.state
  obtain ⟨post,last,out⟩ := written im key h.layout id (by rw [clk.sp];omega)
    (by omega) (by rw [clk.sp];omega) next
  refine ⟨post,(run h post).mpr ⟨v,ok,yes,last⟩,out.snap,out.size,out.time,?_,
    out.trace.trans (OwnerEmit.loggedTrace _ (clk.quiet.trans frame.trace))⟩
  intro x hi no
  rw [out.frame x hi no,clk.keep x hi,frame.keep x (by omega)]

theorem committed (h : Linked s mp sp ap feed clock e lookup m st a f)
    (id : field a 75 4 = field m 42 4) (ok : Observe.refresh mp sp ap feed clock s = .ok () t) :
    ∃ r ev, Observation.refresh e ObserveFeed.oracle lookup m st a f = some (r,ev) ∧
      Effect s t ap clock e.clock r ev := by
  obtain ⟨v,feedOk,yes,last⟩ := (run h t).mp ok
  have rule := ObserveFeed.decision h.feedData
  have im := (inputs h (rule.frame _ feedOk) (reading h (rule.frame _ feedOk))).1
  obtain ⟨seq,next⟩ := advanced im.snap im.sz last
  have decision := (host e lookup m st a f _ _).mpr ⟨rule.iff.mp ⟨_,feedOk⟩,yes,seq,next,rfl,rfl⟩
  obtain ⟨post,op,out⟩ := complete h id decision
  rw [ok] at op
  cases op
  exact ⟨_,_,decision,out⟩

end Program.ObserveRefresh
