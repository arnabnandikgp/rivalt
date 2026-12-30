import FundSampleFrame

namespace Program.FundSampleFinish
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Epoch FundingWire FundSampleData FundSampleFrame FundSampleHost

def finish (r m a f x i q seq now : Ptr) : SolanaM Unit := do
  FundSampleWrite.write x i q seq now
  Fund.emitSample r m a f x i q

structure Effect (s t : SvmState) (x : Ptr) (post : Raw) (log : Bytes) : Prop where
  data : BytesAt t x post.data
  size : post.data.length = 150
  keep : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat → ¬ inSpanNat x 150 j → t.mem j = s.mem j
  trace : traceOf t = traceOf (OwnerTriple.logged s [log])

variable {s t : SvmState} {r m a f x i q seq now : Ptr} {rep terms risk fund prev z : Raw}
    {ix log : Bytes} {c : RiskWire.Clock} {p : Quotient} {y : Int × Nat}

theorem run (d : Data s r m a f x i rep terms risk fund prev ix) (h : Pointers r m a f x i q)
    (v : Fields s q c p y) (room : 328 ≤ s.stackSp.toNat) (above : s.stackSp.toNat ≤ q.toNat)
    (seq : UInt64) (clock : now.toBitVec.toInt = c.time) :
    ∃ t, finish r m a f x i q seq now s = .ok () t ∧
      Effect s t x (updated prev ix seq now p y) (event rep terms risk fund prev ix seq c p y) := by
  obtain ⟨u,store,w,level⟩ := FundSampleWrite.run
    ⟨d.acc.image,d.instruction.image,d.lenX,d.lenI,h.below,h.acc,v.rate,v.sum,v.coverage⟩ seq now
  have im := FundSampleFrame.emit (z := updated prev ix seq now p y) d h v room above w level
  obtain ⟨t,send,logged⟩ := FundSampleEmit.run im
  rw [payload d.lenX d.lenI seq now c clock] at logged
  refine ⟨t,(bind_ok_iff ..).mpr ⟨(),_,store,send⟩,?_,w.full,?_,?_⟩
  · refine ⟨w.out.data.fits,?_⟩
    intro j hj
    have fits : x.toNat + (updated prev ix seq now p y).data.length ≤ 2^64 := w.out.data.fits
    have lower := d.acc.above
    rw [logged.keep _ (by rw [level,u64_add_ofNat_toNat_noWrap (by omega)];omega)]
    exact w.out.data.data j hj
  · intro j lo no
    exact (logged.keep j (by rw [level];exact lo)).trans (w.out.frame j (by rw [w.full];exact no))
  · exact logged.trace.trans (OwnerEmit.loggedTrace _ w.out.quiet)

end Program.FundSampleFinish
