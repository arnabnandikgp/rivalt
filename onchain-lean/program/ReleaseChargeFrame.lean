import ReleaseCharged
import CollectLedgerFrame
import CollectWitness

namespace Program.ReleaseChargeFrame
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Portfolio
open ReleaseSlot ReleaseQuote ReleasePool CollectShardHost
variable {s t u v y : SvmState} {ctx pp row lp acc seq : Ptr} {p pool : Raw} {x : Row}
    {f : Custody.State} {e : Env} {domain : Key} {xs : List Raw} {keys : RiskWire.Keys}
    {used : List Key} {st out : Cross.Stage}

open ReleaseCharged
variable (h : Selected s t ctx pp row lp acc domain p pool x f xs used)
    (a : Applied t y ctx pp row lp acc seq domain p x f)

include h a in
theorem keep (j : Ptr) (ge : t.stackSp.toNat ≤ j.toNat)
    (sum : j.toNat < ctx.toNat+128 ∨ ctx.toNat+152 ≤ j.toNat)
    (dust : j.toNat < row.toNat+64 ∨ row.toNat+80 ≤ j.toNat)
    (pos : ¬ inSpanNat pp 157 j) (led : CollectLedgerFrame.Outside lp j)
    (shard : j.toNat < (AccountView.dataPtr acc).toNat+48 ∨ (AccountView.dataPtr acc).toNat+88 ≤ j.toNat) :
    y.mem j = t.mem j := by
  obtain ⟨u,receipt,write⟩ := a.effects
  obtain ⟨v,eff,stable⟩ := receipt.changes
  obtain ⟨w,pending,post⟩ := eff.history
  exact (write.frame j (by rw [ReleaseSlot.size h.data.size];exact pos)).trans
    ((stable j ge).trans ((post.keep j shard).trans (pending.keep j sum dust led.1 led.2)))

include h a in
theorem fixed (j : Ptr) (ge : row.toNat+80 ≤ j.toNat) (pos : ¬ inSpanNat pp 157 j)
    (led : CollectLedgerFrame.Outside lp j)
    (shard : j.toNat < (AccountView.dataPtr acc).toNat+48 ∨ (AccountView.dataPtr acc).toNat+88 ≤ j.toNat) :
    y.mem j = s.mem j := by
  have gap := h.data.gap
  have lo := h.data.below
  have below := h.effect.level
  have k : s.stackSp.toNat ≤ j.toNat := by omega
  exact (keep h a j (by omega) (by omega) (by omega) pos led shard).trans
    (h.effect.keep j k (by omega))

include h a in
theorem finish (z : SvmState) :
    Collect.finish ctx y = .ok () z ↔ Cross.accountSet xs (pool.account.key :: used) = true ∧ z = y := by
  have d := h.data
  have low := d.below
  have gap := d.gap
  have start := d.keyLo
  have bound := d.keyHi
  have last := d.high
  have order := h.order
  have fit := h.view.hi
  have same (off : Nat) (le : off ≤ 32) :
      y.readU64 (ctx+UInt64.ofNat off) = t.readU64 (ctx+UInt64.ofNat off) := by
    have addr : (ctx+UInt64.ofNat off).toNat = ctx.toNat+off := u64_add_ofNat_toNat_noWrap (by omega)
    exact MemBytes.readU64_of_mem_eq (by omega) (fun j ge lt =>
      keep h a j (by omega) (by omega) (by omega) (by unfold inSpanNat;omega)
        (by unfold CollectLedgerFrame.Outside;omega) (by omega))
  have seen := CollectWitness.sameBits (t := y) (CollectWitness.seen h.view)
    ⟨same 24 (by decide),same 32 (by decide)⟩
  exact CollectMask.complete seen.size h.view.cap h.view.distinct seen.known seen.tracked z

end Program.ReleaseChargeFrame
