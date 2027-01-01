import LaneEndCarryBridge

namespace Program.LaneEndCarryTail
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

def afterPayment (b m l p r f prior n : Ptr) (k : Bool) : SolanaM Unit := do
  finalize m p r f prior n
  LaneEndSteps.tail b m l p k

variable {ledger : Ledger} {y : State}

abbrev base (budget ma lane pos row : Raw) (ledger : Ledger) :=
  initial budget ma lane pos (read row.data 76 16) (read row.data 92 8) ledger

variable (h : Setup s b m l p d ma lane pos)
    (pre : Input s b d budget (credited ma (base budget ma lane pos row ledger).money) lane pos)
    (extra : At s r 100 row) (apart : d.p.toNat+157 ≤ r.toNat)
    (space : 680 < s.stackSp.toNat)
    (live : byte pos 44 = 0)
    (tms : Terms row (base budget ma lane pos row ledger) f prior)
    (fund : Funded ma pos (base budget ma lane pos row ledger).money paid)
    (len : n.toNat = (if LaneEndMoney.credit (base budget ma lane pos row ledger).money = 0 then 1 else 3))

include fund in
theorem chosen (ok : settle (base budget ma lane pos row ledger) k = some y) :
    result (base budget ma lane pos row ledger) k paid = y := by
  obtain ⟨_,_,z,release,rfl⟩ := LaneEndRule.decision.mp ok
  obtain ⟨_,l,done,eq⟩ := LaneEndMoney.decision.mp release
  rw [fund.credited] at done
  cases done
  rw [← eq]
  rfl

include h pre extra apart space tms fund len
open LaneEndCarryBridge

theorem beginStep (k : Bool) :
    let x := base budget ma lane pos row ledger
    ∃ t, finalize m p r f prior n s = .ok () t ∧
      Commit s t p r pos row (result x k paid).money.prior (LaneEndEvents.residual ma pos x (result x k paid)) ∧
      Setup t b m l p d ma lane pos ∧ Input t b d budget (credited ma x.money) lane (drained pos) := by
  have yes : fits row 92 := (fund.units.resolve_left tms.nonzero).2
  have countOk := (LaneEndCarry.length tms n).mpr len
  obtain ⟨t,run,log⟩ := committed (carryInput h apart pre fund.margin extra) tms yes countOk k paid
  exact ⟨t,run,log,setup h pre apart space log,images h pre apart log⟩

include live
theorem refusal (eligible : withdrawable (base budget ma lane pos row ledger) k = true)
    (no : settle (base budget ma lane pos row ledger) k = none) :
    let x := base budget ma lane pos row ledger
    ∃ c u, afterPayment b m l p r f prior n k s = .err c u ∧ (c = 6009 ∨ c = 6010) ∧
      traceOf u = traceOf (OwnerTriple.logged s [LaneEndEvents.residual ma pos x (result x k paid)]) ∧
      OwnerReceipt.visible s (.err c u) = s := by
  obtain ⟨_,first,log,start,im⟩ := beginStep h pre extra apart space tms fund len k
  obtain ⟨c,u,fail,code,trace,_⟩ := LaneEndTail.refusal start fund im live eligible rfl no
  refine ⟨c,u,?_,code,trace.trans log.trace,rfl⟩
  rw [afterPayment,MakerClock.bind first]
  exact fail

structure Output (s u : SvmState) (b r : Ptr) (d : Loc) (budget ma lane pos row : Raw)
    (x y : State) : Prop where
  allocation : BytesAt u b (writeBudget budget y).data
  margin : At u d.m 1698 (writeMargin ma y)
  book : At u d.l 191 (writeLane lane y)
  position : At u d.p 157 (writePos pos y)
  residual : At u r 100 (LaneEndPrior.output row y.money.prior)
  outside : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat →
    ¬inSpanNat b 76 j → ¬inSpanNat d.m 1698 j → ¬inSpanNat d.l 191 j → ¬inSpanNat d.p 157 j →
    ¬inSpanNat r 100 j → u.mem j = s.mem j
  trace : traceOf u = traceOf (OwnerTriple.logged s (LaneEndEvents.events s.slot budget ma lane pos x y))

theorem accepted (ok : settle (base budget ma lane pos row ledger) k = some y) :
    ∃ u, afterPayment b m l p r f prior n k s = .ok () u ∧
      Output s u b r d budget ma lane pos row (base budget ma lane pos row ledger) y := by
  obtain ⟨t,first,log,start,im⟩ := beginStep h pre extra apart space tms fund len k
  rw [chosen fund ok] at log
  obtain ⟨u,op,out⟩ := LaneEndTail.success start fund im live (LaneEndRule.decision.mp ok).1 rfl ok
  have lev := log.level
  have low := h.high
  have a := pre.prior
  have c := d.first
  have z := d.second
  refine ⟨u,?_,out.allocation,out.margin,out.book,out.position,⟨⟨log.residual.image.fits,?_⟩,log.residual.size⟩,?_,?_⟩
  · rw [afterPayment,MakerClock.bind first]
    exact op
  · intro i hi
    have size := log.residual.size
    have bound := log.residual.image.fits
    have off : (r+UInt64.ofNat i).toNat = r.toNat+i := u64_add_ofNat_toNat_noWrap (by omega)
    rw [out.outside _ (by omega) (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)
      (by unfold inSpanNat;omega) (by unfold inSpanNat;omega),log.residual.image.data]
  · intro j above nb nm nl np nr
    exact (out.outside j (by omega) nb nm nl np).trans
      (log.outside j above (by rw [← h.isolate];exact np) nr)
  · have stamp : t.slot = s.slot := congrArg (fun z => z.2.1) log.trace
    rw [out.trace,stamp,LaneEndTail.logs log.trace,LaneEndEvents.events,ite_eq_right tms.nonzero]
    simp only [LaneEndFinish.finalEvents,OwnerTriple.logged,List.map_append,List.append_assoc]

end Program.LaneEndCarryTail
