import ReleaseChargeFrame
import CollectFundsEnd

namespace Program.ReleaseChargeImage
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Portfolio
open ReleaseSlot ReleaseQuote ReleasePool CollectShardHost
variable {s t u v y : SvmState} {ctx pp row lp acc seq : Ptr} {p pool : Raw} {x : Row}
    {f : Custody.State} {e : Env} {domain : Key} {xs : List Raw} {keys : RiskWire.Keys}
    {used : List Key} {st out : Cross.Stage}

open ReleaseCharged CollectCharge CollectDistribution

def event (domain : Key) (p pool : Raw) (x : Row) (seq : Ptr) :=
  let c := ReleasePayment.credit x
  Cross.collectionLog domain p.account.key x c seq (funds pool c) (residue pool c)

theorem images (h : Selected s t ctx pp row lp acc domain p pool x f xs used)
    (a : Applied t y ctx pp row lp acc seq domain p x f) :
    BytesAt y (AccountView.dataPtr acc) (updated pool (ReleasePayment.credit x) seq) ∧
    BytesAt y pp (settledPosition p x).data ∧ CollectFunding.Allocation y lp f (due x).toNat ∧
    CollectDebit.Paid y ctx (due x).toNat ∧
    traceOf y = traceOf (OwnerTriple.logged s [event domain p pool x seq]) ∧
    y.stackSp.toNat+368 = s.stackSp.toNat := by
  obtain ⟨u,receipt,out⟩ := a.effects
  obtain ⟨v,eff,stable⟩ := receipt.changes
  have im : BytesAt t (AccountView.dataPtr acc) pool.data := ⟨h.image.bytes.fits,h.image.bytes.data⟩
  have bytes := CollectPostImage.written eff h.pos.layout im h.size
  have size := ReleaseSlot.size h.data.size x
  have lo := h.data.below
  have gap := h.data.gap
  have left := h.data.keyLo
  have start := h.data.keyHi
  have stop := h.data.high
  have order := h.order
  have bound := h.pos.layout.fits
  have same (j : Ptr) (ge : ctx.toNat ≤ j.toNat) (ex : j.toNat < pp.toNat ∨ lp.toNat ≤ j.toNat) :
      y.mem j = v.mem j :=
    (out.frame j (by unfold inSpanNat;omega)).trans (stable _ (by omega))
  have allocation := CollectLedgerFrame.preserve eff.ledger (t := y) (by omega)
    (fun j ge _ => same j (by omega) (by omega))
  have cost : y.readU64 (ctx+144) = v.readU64 (ctx+144) := by
    have pos : (ctx+144).toNat = ctx.toNat+144 := u64_add_ofNat_toNat_noWrap (k := 144) (by omega)
    exact MemBytes.readU64_of_mem_eq (by omega) (fun j ge lt => same _ (by omega) (by omega))
  have ticks : WideMemory.value y (ctx+128) = WideMemory.value v (ctx+128) := by
    have pos : (ctx+128).toNat = ctx.toNat+128 := u64_add_ofNat_toNat_noWrap (k := 128) (by omega)
    exact WideMemory.unchanged (by unfold WideMemory.Fits;omega) (fun j ge lt => same _ (by omega) (by omega))
  have sz := h.size
  have principal : WideMemory.value t (AccountView.dataPtr acc+48) = read pool.data 48 16 := WideMemory.read im 48 (by omega)
  have dust : WideMemory.value t (AccountView.dataPtr acc+64) = read pool.data 64 16 := WideMemory.read im 64 (by omega)
  have log := a.trace.trans (OwnerEmit.loggedTrace _ h.effect.trace)
  rw [CollectLogged.event,principal,dust] at log
  have level := a.level
  have depth := h.effect.level
  have paid := eff.price
  rw [Nat.zero_add] at allocation paid
  refine ⟨CollectLogFrame.transport bytes (fun j ge _ => same j (by omega) (by omega)),out.data,
    allocation,⟨ticks.trans paid.ticks,by rw [cost,paid.charged]⟩,?_,by omega⟩
  simpa only [event,ReleasePayment.credit,total,funds,residue,paymentAt,Int.toNat_natCast] using log

end Program.ReleaseChargeImage
