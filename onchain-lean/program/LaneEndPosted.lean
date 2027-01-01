import LaneEndAfterPay

namespace Program.LaneEndPosted
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open AccountView (dataPtr keyPtr)
open LaneEndFrame LaneEndAdvance LaneEndTailKeys LaneEndFunding
open LaneEndCredit (Ledger limit pay)
open LaneEndCarryTail (base)
open LaneEndRule (State settle withdrawable)
variable {m b l p q r : Ptr} {budget row cash : Raw} {d : Loc} {x y : State}
    {v w : SvmState} {paid old : Ledger} {k : Bool} {value : Nat}
open LaneEndCarry (Terms amount result)
open LaneEndCounter (fits)
open LaneEndMoney (credit)
open LaneEndCarryTail (afterPayment)
variable {f prior n pid : Ptr}
open LaneEndAfterPay (Prepared Denied pending)
open LaneEndLedger (ledger)
variable {logs : List Bytes} {op next : SolanaM Unit}

theorem transfer (same : op s = next t) (quiet : traceOf t = traceOf s)
    (denied : Denied t next logs) : Denied s op logs := by
  obtain ⟨c,v,err,tr,_⟩ := denied
  exact ⟨c,v,same.trans err,tr.trans (LaneEndTail.logs quiet),rfl⟩

theorem untouched (h : Setup s b m l p d ma lane pos)
    (im : Input s b d budget ma lane pos)
    (extra : At s r 100 row) (apart : d.p.toNat+157 ≤ r.toNat)
    (space : 680 < s.stackSp.toNat)
    (zero : credit (base budget ma lane pos row old).money = 0) :
    Prepared s b m l p r d budget ma lane pos row old old := by
  have ms := im.margin.size
  refine ⟨h,?_,extra,apart,ms,space,by rw [zero];rfl,.inl zero⟩
  have same : credited ma (base budget ma lane pos row old).money = ma := by
    rw [credited,zero,Nat.add_zero]
    change {ma with data := put ma.data 83 (encode 8 (read ma.data 83 8))} = ma
    rw [LaneEndPrior.restore _ _ _ (by omega)]
  rw [same]
  exact im

theorem posted (h : Setup s b m l p d ma lane pos)
    (im : Input s b d budget ma lane pos)
    (extra : At s r 100 row) (apart : d.p.toNat+157 ≤ r.toNat)
    (space : 680 < s.stackSp.toNat)
    (eff : LaneEndPaid.Effect s t d.m q ma cash value paid)
    (depth : t.stackSp = s.stackSp) (beyond : d.p.toNat+157 ≤ q.toNat)
    (disjoint : r.toNat+100 ≤ q.toNat ∨ q.toNat+76 ≤ r.toNat)
    (amountEq : value = credit (base budget ma lane pos row (ledger cash)).money)
    (paidOk : pay (ledger cash) value = some paid)
    (cap : read ma.data 83 8 + value ≤ limit) :
    Prepared t b m l p r d budget ma lane pos row (ledger cash) paid := by
  exact ⟨LaneEndRebase.keys h eff depth beyond,LaneEndRebase.images im eff beyond amountEq,
    LaneEndRebase.residual extra eff apart disjoint,apart,im.margin.size,
    by rw [depth];exact space,amountEq ▸ paidOk,.inr (amountEq ▸ cap)⟩

theorem length (size : cash.data.length = 76) (a : Ledger) :
    (LaneEndLedger.record cash a).data.length = 76 := by
  have first := LaneEndField.len (a:=cash) (i:=44) (n:=8) (v:=a.active) (by omega)
  rw [LaneEndLedger.record,LaneEndField.len,LaneEndField.len,first,size]
  · rw [first,size];decide
  · rw [LaneEndField.len,first,size]
    · decide
    · rw [first,size];decide

theorem preserved (h : Prepared t b m l p r d budget ma lane pos row (ledger cash) paid)
    (im : BytesAt t q (LaneEndLedger.record cash paid).data)
    (size : cash.data.length = 76) (beyond : d.p.toNat+157 ≤ q.toNat)
    (disjoint : r.toNat+100 ≤ q.toNat ∨ q.toNat+76 ≤ r.toNat)
    (ok : settle (base budget ma lane pos row (ledger cash)) k = some y)
    (out : LaneEndCarryTail.Output t u b r d budget ma lane pos row
      (base budget ma lane pos row (ledger cash)) y) :
    At u q 76 (LaneEndLedger.record cash y.money.ledger) := by
  obtain ⟨_,_,_,release,rfl⟩ := LaneEndRule.decision.mp ok
  obtain ⟨_,a,op,rfl⟩ := LaneEndMoney.decision.mp release
  change pay (ledger cash) _ = _ at op
  rw [h.paidOk] at op
  cases op
  have sz := length size paid
  change At u q 76 (LaneEndLedger.record cash paid)
  refine ⟨⟨im.fits,?_⟩,sz⟩
  intro i hi
  have bound := im.fits
  have low := h.keys.high
  have first := d.first
  have second := d.second
  have prior := h.start.prior
  have off : (q+UInt64.ofNat i).toNat = q.toNat+i := u64_add_ofNat_toNat_noWrap (by omega)
  rw [out.outside _ (by omega) (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)
      (by unfold inSpanNat;omega) (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)]
  exact im.data i hi

end Program.LaneEndPosted
