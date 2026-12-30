import ReleaseBridge

namespace Program.ReleaseReceipt
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Portfolio
open ReleaseRoute ReleaseBranch ReleasePayment
variable {s t u v y post : SvmState} {ctx n left right seq rev i width : Ptr} {b : Slots}
    {mode : Mode} {out : Cross.Stage} {change : Venue.Tick.Change} {ledger : Raw}
    {ix : Bytes} {specs : List SerializedAccSpec}

open ReleaseRequest
variable {w : Book} {res : List Raw × List Bytes}
open ReleaseFlowWrite ReleaseFlowResult ReleaseReorder

def balances (w : Book) (n left right : Ptr) (ledger : Raw) :=
  let y := credit w.x
  0 < n.toNat ∧ (word w.p 137).toNat ≤ left.toNat ∧ right.toNat = (word w.m 83).toNat+n.toNat ∧
  (left.toNat : Int)+right.toNat+y.atoms = ((word w.p 45).toNat : Int)+(word w.m 83).toNat ∧
  y.atoms*unit = y.pool+y.dust ∧ 0 ≤ y.dust ∧ y.dust < unit ∧
  n.toNat ≤ capacity (word w.p 45).toNat (word w.p 137).toNat [w.x] ∧
  read ledger.data 44 8 + y.atoms.toNat = read w.l.data 44 8 ∧
  read ledger.data 60 8 = read w.l.data 60 8 + y.atoms.toNat ∧
  read ledger.data 52 8 = read w.l.data 52 8 ∧
  (word ledger 68).toNat = (word w.l 68).toNat + (if y.atoms.toNat = 0 then 0 else 1)

theorem accounted (pay : w.amount n left right)
    (paid : Venue.Release.credit w.l (credit w.x).atoms.toNat = some ledger)
    (sz : w.l.data.length = 76) : balances w n left right ledger := by
  obtain ⟨pos,held,r,equity,cost,lo,hi,capacity⟩ := Venue.Release.releaseFunded pay
  exact ⟨pos,held,r,equity,cost,lo,hi,capacity,Venue.Release.reclassifies paid sz⟩

structure Receipt (s post : SvmState) (b : Slots) (ctx : Ptr) (w : Book)
    (ix : Bytes) (left right : Ptr) (c : Venue.Tick.Change) (out : Cross.Stage)
    (seq rev : Ptr) (ledger : Raw) : Prop where
  decision : accepts w (CashDecoded.amount ix) left right c out seq rev ledger
  host : Venue.Release.dispatch w.e ix w.accounts =
    some (result w (CashDecoded.amount ix) left right c out seq rev ledger)
  accounting : balances w (CashDecoded.amount ix) left right ledger
  trace : traceOf post = traceOf (OwnerTriple.logged s
    (result w (CashDecoded.amount ix) left right c out seq rev ledger).2)
  record : BytesAt post (AccountView.dataPtr b.record) (ReleaseRevision.record w.record c.location seq).data
  margin : BytesAt post (AccountView.dataPtr b.margin) (ReleasePayStore.parent w.m right rev).data
  pos : BytesAt post (AccountView.dataPtr b.pos) (position w.p w.x left).data
  cash : BytesAt post (AccountView.dataPtr b.ledger) ledger.data
  remaining : ∃ mode v, pageImages mode post (w.plan left) out ∧
    poolChange v post b (w.plan left) mode w.keys w.x out ∧
    (∀ k : Key, k ≠ w.keys.settlement → k ∉ names mode →
      RiskWire.lookup out.remaining k = RiskWire.lookup w.xs k) ∧
    (∀ j : Ptr, ctx.toNat+432 ≤ j.toNat → v.mem j = s.mem j) ∧
    (∀ j : Ptr, ctx.toNat+432 ≤ j.toNat → mode.outside j →
      protects v b (w.plan left) w.keys w.x j → post.mem j = s.mem j)

variable (h : ReleaseBridge.Input s t u i specs ix b ctx width w)
include h

theorem entry (ok : Release.entry i s = .ok () post) :
    ∃ left right c out seq rev ledger, Receipt s post b ctx w ix left right c out seq rev ledger := by
  obtain ⟨left,right,v,pay,arrive,op⟩ := (ReleaseBalance.entry h.linked).mp ok
  obtain ⟨go,quiet,keep⟩ := ReleaseBridge.forward h pay arrive
  obtain ⟨mode,input⟩ := h.tail left right v pay arrive
  obtain ⟨c,stage,j,k,l,r⟩ := ReleaseFlowResult.result input op
  have yes : accepts w (CashDecoded.amount ix) left right c stage j k l := ⟨go,pay,r.accepted⟩
  have host := (ReleaseDispatch.spec h.resolved h.linked.req).mpr
    ⟨left,right,c,stage,j,k,l,yes,rfl⟩
  exact ⟨left,right,c,stage,j,k,l,yes,host,accounted pay r.accepted.2.2.1 input.row.size,
    r.trace.trans (ReleaseFlowResult.append _ quiet),r.record,r.margin,r.pos,r.cash,mode,v,
    r.pages,r.poolData,r.others,keep,fun j ge page ex => (r.frame j ge page ex).trans (keep _ ge)⟩

theorem decision :
    (∃ post, Release.entry i s = .ok () post) ↔ ∃ res, Venue.Release.dispatch w.e ix w.accounts = some res := by
  constructor
  · rintro ⟨_,ok⟩
    obtain ⟨_,_,_,_,_,_,_,proof⟩ := entry h ok
    exact ⟨_,proof.host⟩
  · rintro ⟨_,ok⟩
    exact ReleaseBridge.admitted h ok

theorem refused (no : Venue.Release.dispatch w.e ix w.accounts = none) :
    (∃ code post, Release.entry i s = .err code post) ∧
    OwnerReceipt.visible s (Release.entry i s) = s := by
  cases op : Release.entry i s with
  | err code state => exact ⟨⟨code,state,rfl⟩,rfl⟩
  | ok =>
    obtain ⟨_,ok⟩ := (decision h).mp ⟨_,op⟩
    rw [no] at ok
    contradiction

end Program.ReleaseReceipt
