import ReleaseChargeImage

namespace Program.ReleaseChargeLedger
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Portfolio
open ReleaseSlot ReleaseQuote ReleasePool CollectShardHost
variable {s t u v y : SvmState} {ctx pp row lp acc seq : Ptr} {p pool : Raw} {x : Row}
    {f : Custody.State} {e : Env} {domain : Key} {xs : List Raw} {keys : RiskWire.Keys}
    {used : List Key} {st out : Cross.Stage}

open CollectCharge ReleaseCharged
variable {l : Raw}

theorem amount (x : Row) : (ReleasePayment.credit x).atoms.toNat = billed (due x).toNat := by
  simp only [ReleasePayment.credit,CollectDistribution.paymentAt,delta,Int.toNat_natCast,Nat.zero_add,
    show billed 0 = 0 by decide,Nat.sub_zero]

theorem ledger (h : Input s ctx pp row lp e domain p xs keys used x f)
    (found : Selected s t ctx pp row lp acc domain p pool x f xs used)
    (a : Applied t y ctx pp row lp acc seq domain p x f)
    (im : BytesAt s lp l.data) (sz : l.data.length = 76) :
    ReleaseLedger.Input y ctx lp l (ReleasePayment.credit x).atoms.toNat := by
  obtain ⟨_,_,alloc,price,_,_⟩ := ReleaseChargeImage.images found a
  have q := h.before.quote
  have enough := CollectFunding.enough q.alloc q.bounds q.backed q.cash
  have active : (s.readU64 (lp+44)).toNat = read l.data 44 8 := read64 im 44 (by omega)
  have fees : (s.readU64 (lp+52)).toNat = read l.data 52 8 := read64 im 52 (by omega)
  have poolWord : (s.readU64 (lp+60)).toNat = read l.data 60 8 := read64 im 60 (by omega)
  have ok : ReleaseLedger.allowed l (billed (due x).toNat) := by
    unfold CollectLedger.Enough at enough
    rw [active,fees,poolWord,delta,Nat.zero_add,show billed 0 = 0 by decide] at enough
    unfold ReleaseLedger.allowed
    omega
  have high := h.before.high
  have last := found.order
  have low := found.pos.layout.ledger
  have fixed : CollectLedgerFrame.Fixed s y lp := fun j ge lt ex =>
    ReleaseChargeFrame.fixed found a j (by omega) (by unfold inSpanNat;omega) ex (by omega)
  let bal : CashEntry.Balances :=
    ⟨{f with active := y.readU64 (lp+44),settlement := y.readU64 (lp+60)},0,0,0⟩
  have image := CollectFundsEnd.reconstruct (bal := bal) im sz fixed rfl rfl
  have act := alloc.active
  have settle := alloc.settlement
  have prev := q.alloc.active
  have before := q.alloc.settlement
  rw [active,show billed 0 = 0 by decide] at prev
  rw [poolWord,show billed 0 = 0 by decide] at before
  have aa : (y.readU64 (lp+44)).toNat = read l.data 44 8 - billed (due x).toNat := by omega
  have bb : (y.readU64 (lp+60)).toNat = read l.data 60 8 + billed (due x).toNat := by omega
  have nz : billed (due x).toNat ≠ 0 := by have := q.pos;have := round (due x).toNat;omega
  rw [amount]
  refine ⟨?_,sz,fun _ => ok,price.charged⟩
  simp only [CollectFundsEnd.posted,bal,write64,aa,bb] at image
  rw [ReleaseLedger.staged,ite_eq_right nz]
  exact image

end Program.ReleaseChargeLedger
