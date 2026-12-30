import ReleaseCollectRow

namespace Program.ReleaseCollectPaid
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Portfolio
open ReleaseQuote ReleasePool CollectShardHost
variable {s t u v y : SvmState} {ctx pp row lp acc seq : Ptr} {p pool : Raw} {x : Row}
    {f : Custody.State} {e : Env} {domain : Key} {xs : List Raw} {keys : RiskWire.Keys}
    {used : List Key} {st out : Cross.Stage}

open ReleaseCollectRow CollectTable
variable {l : Raw} (h : Input s ctx pp row lp e domain p xs keys (riskKeys keys st.used) x f)
  (same : RiskWire.lookup st.remaining keys.settlement = RiskWire.lookup xs keys.settlement)

include h same in
theorem accepted :
    (∃ y, Collect.applyRow ctx (pp+53) row lp s = .ok () y) ↔
      ∃ result, host e domain p st keys x = some result := by
  let orig := {st with remaining := xs}
  have pos : 0 < (ReleasePayment.credit x).pool := by
    have := h.before.quote.pos
    change 0 < due x
    omega
  rw [ReleaseCharged.agrees (st := orig) h,host,CollectShardHost.accepted pos,CollectShardHost.accepted pos]
  simp only [orig,same]

include h same in
theorem result (im : BytesAt s lp l.data) (sz : l.data.length = 76) (init : st.logs = [])
    (op : Collect.applyRow ctx (pp+53) row lp s = .ok () y)
    (ok : host e domain p st keys x = some out) :
    Post s y ctx pp row lp domain p l xs keys x st out := by
  have pos : 0 < (ReleasePayment.credit x).pool := by
    have := h.before.quote.pos
    change 0 < due x
    omega
  obtain ⟨pool,seq,sel,valid,fit,rfl⟩ := (CollectShardHost.paid pos out).mp ok
  rw [same] at sel
  obtain ⟨acc,t,w,found,step,a⟩ := ReleaseCharged.posted h sel valid fit
  rw [op] at step
  cases step
  obtain ⟨poolOut,data,_,_,log,depth⟩ := ReleaseChargeImage.images found a
  have incoming := moved (fun j ge => (found.effect.above h.table.lo h.table.hi j ge).symm) found.image
  refine ⟨data,ReleaseChargeLedger.ledger h found a im sz,
    .inr ⟨pos,pool,seq,acc,sel,incoming,⟨t,found.hit⟩,found.order,rfl,poolOut,ReleaseChargeFrame.fixed found a⟩,?_,?_,?_⟩
  · simpa only [stage,init,List.nil_append,ReleaseChargeImage.event] using log
  · simpa [stage,init] using depth
  · intro z
    rw [ReleaseChargeFrame.finish found a,(RiskWire.lookup_bound sel).2]
    rfl

end Program.ReleaseCollectPaid
