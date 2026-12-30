import CollectPostImage

namespace Program.CollectRowFinal
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents GovernInput CollectTable CollectView CollectVisit Portfolio CollectShardCheck CollectCharge CollectDistribution
open CollectApply CollectLogFrame CollectProgress CollectSerialized WideMemory FundBuffer CollectCarry CollectShard CollectShardHost

/-! For a positive debt, an admitted host credit determines the
two post-images, the ledger allocation and the single log on the source
path. Neither the selected address nor the output state is supplied. -/
variable {s t : SvmState} {ctx a r l : Ptr} {st out : Cross.Stage} {keys : RiskWire.Keys}
    {i : Nat} {e : Env} {used : List Key} {domain account : Key} {x : Row}
    {total prior : Nat} {f : Custody.State}

theorem receipt (h : CollectRowReceipt.Inputs s ctx a r l e domain account st keys used i x total prior f)
    (ok : Cross.credit e.runtime domain account st keys x (paymentAt total prior x) = some out)
    (step : Collect.applyRow ctx (slot a i) r l s = .ok () t) :
    let y := paymentAt total prior x
    ∃ pool seq acc, RiskWire.lookup st.remaining keys.settlement = some pool ∧
      Image (input s) acc pool ∧ stage domain account st keys x y pool seq = out ∧
      BytesAt t (AccountView.dataPtr acc) (CollectShardHost.updated pool y seq) ∧
      BytesAt t a (Cross.updateSlot st.margin i (settled x)).data ∧
      CollectFunding.Allocation t l f (prior+(due x).toNat) ∧
      CollectDebit.Paid t ctx (prior+(due x).toNat) ∧
      traceOf t = traceOf (OwnerTriple.logged s
        [Cross.collectionLog domain account x y seq (funds pool y) (residue pool y)]) ∧
      t.stackSp.toNat+368 = s.stackSp.toNat := by
  have pos : 0 < (paymentAt total prior x).pool := by
    have := h.before.quote.pos
    change 0 < due x
    omega
  obtain ⟨pool,seq,sel,valid,fit,eq⟩ := (paid pos out).mp ok
  obtain ⟨acc,w,y,run,im,_,fr,found,applied⟩ := CollectRowReceipt.posted h sel valid fit
  rw [step] at run
  cases run
  have len := h.size pool sel
  have order := CollectRowReceipt.incoming h sel found
  have layout := (position h.before fr im len valid order).layout
  have top := layout.fits
  obtain ⟨margin,_⟩ := CollectCarry.move h.before fr (by omega)
  have depth := fr.level
  have start := h.before.below
  have remaining := applied.level
  obtain ⟨poolOut,marginOut,alloc,amount,log⟩ := CollectPostImage.result applied layout
    (pool := pool) ⟨im.bytes.fits,im.bytes.data⟩ len margin (by omega) h.before.bound
  exact ⟨pool,seq,acc,sel,moved (fun j ge => (fr.above h.view.lo h.view.hi j ge).symm) im,
    eq,poolOut,marginOut,alloc,amount,log.trans (OwnerEmit.loggedTrace _ fr.trace),by omega⟩

end Program.CollectRowFinal
