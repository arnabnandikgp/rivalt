import ReleasePool

namespace Program.ReleaseCharged
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Portfolio
open ReleaseSlot ReleaseQuote ReleasePool CollectShardHost
variable {s t u v y : SvmState} {ctx pp row lp acc seq : Ptr} {p pool : Raw} {x : Row}
    {f : Custody.State} {e : Env} {domain : Key} {xs : List Raw} {keys : RiskWire.Keys}
    {used : List Key} {st out : Cross.Stage}

structure Applied (t y : SvmState) (ctx pp row lp acc seq : Ptr) (domain : Key)
    (p : Raw) (x : Row) (f : Custody.State) : Prop where
  effects : ∃ u, CollectLogged.Receipt t u ctx row lp (AccountView.dataPtr acc) seq
    domain p.account.key x (total x) 0 f ∧ StoreImage.Updated u y pp (settledPosition p x).data
  trace : traceOf y = traceOf (OwnerTriple.logged t
    [CollectLogged.event t (AccountView.dataPtr acc) seq domain p.account.key x (total x) 0])
  level : y.stackSp.toNat+264 = t.stackSp.toNat

theorem posted (h : Input s ctx pp row lp e domain p xs keys used x f)
    (sel : RiskWire.lookup xs keys.settlement = some pool)
    (valid : CollectShardCheck.Valid e pool domain x.market) (fit : Fits pool (ReleasePayment.credit x) seq) :
    ∃ acc t y, Selected s t ctx pp row lp acc domain p pool x f xs used ∧
      Collect.applyRow ctx (pp+53) row lp s = .ok () y ∧ Applied t y ctx pp row lp acc seq domain p x f := by
  obtain ⟨acc,t,found⟩ := resolve h sel valid
  have d := found.data
  obtain ⟨u,op,done⟩ := CollectLogged.logged found.hit found.pos d.quote
    (d.market.trans (ReleaseSlot.leg p).1.symm) (d.leg.trans (ReleaseSlot.leg p).2.symm)
    d.cell.checkpoint ((compatible found.image found.size).mp fit)
  obtain ⟨v,eff,stable⟩ := done.changes
  have lo := d.below
  have gap := d.gap
  have left := d.keyLo
  have right := d.keyHi
  have endAt := d.high
  have size := d.size
  have front := d.image.fits
  have im : BytesAt u pp p.data := CollectLogFrame.transport d.image (fun j ge lt =>
    (stable j (by omega)).trans (CollectLogFrame.keep found.pos eff j (.inr (.inr (.inl (by omega))))))
  have src : BytesAt u row (CollectCopy.body x) := by
    apply CollectLogFrame.transport (CollectCopy.bytes d.cell (by omega))
    intro j ge lt
    simp only [CollectCopy.body,Cross.enc,List.length_append,width] at lt
    exact (stable j (by omega)).trans (CollectLogFrame.keep found.pos eff j (.inr (.inl (by omega))))
  obtain ⟨y,last,image,same⟩ := copied im size src (by omega)
  have pos : 0 < WideMemory.value s (row+48) := by rw [h.before.quote.due];exact h.before.quote.pos
  rw [CollectCopy.pay pos,CollectSequence.bind op]
  exact ⟨acc,t,y,found,last,⟨u,done,image⟩,image.quiet.trans done.trace,by rw [same];exact done.stack⟩

theorem agrees (h : Input s ctx pp row lp e domain p st.remaining keys used x f) :
    (∃ y, Collect.applyRow ctx (pp+53) row lp s = .ok () y) ↔
      ∃ result, Cross.credit e.runtime domain p.account.key st keys x (ReleasePayment.credit x) = some result := by
  have pos : 0 < (ReleasePayment.credit x).pool := by
    have := h.before.quote.pos
    change 0 < due x
    omega
  rw [CollectShardHost.accepted pos]
  constructor
  · rintro ⟨_,ok⟩
    exact necessary h ok
  · rintro ⟨pool,seq,sel,valid,fit⟩
    obtain ⟨_,_,y,_,ok,_⟩ := posted h sel valid fit
    exact ⟨y,ok⟩

end Program.ReleaseCharged
