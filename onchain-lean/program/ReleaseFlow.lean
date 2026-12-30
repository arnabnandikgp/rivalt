import ReleaseReorder

namespace Program.ReleaseFlow
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Portfolio
open ReleaseSlot ReleaseRoute ReleaseBranch TickPath
variable {s t u v y : SvmState} {ctx n left right seq rev : Ptr} {o m p l pool ledger : Raw} {x : Row}
    {b : Slots} {z : Plan} {mode : Mode} {keys : RiskWire.Keys} {out : Cross.Stage}
    {change : Venue.Tick.Change} {a dest : Site} {cap : Ptr}

open ReleaseReorder

def clear (q : Ptr) : Mode → Prop
  | .inactive => True
  | .indexed a dest _ =>
    (q.toNat+88 ≤ a.p.toNat ∨ a.p.toNat+4393 ≤ q.toNat) ∧
    (q.toNat+88 ≤ dest.p.toNat ∨ dest.p.toNat+4393 ≤ q.toNat)

structure Input (s : SvmState) (b : Slots) (ctx : Ptr) (z : Plan) (mode : Mode)
    (o m p l : Raw) (keys : RiskWire.Keys) (x : Row) : Prop where
  row : ReleaseCollectRow.Ready s ctx (AccountView.dataPtr b.pos) (ctx+160) (AccountView.dataPtr b.ledger)
    z.e z.domain.account.key p l z.xs keys (names mode) x
  members : mode.Input s b ctx z
  cash : ReleasePayStore.Input s (AccountView.dataPtr b.margin) (AccountView.dataPtr b.pos) m p
  headers : OwnerPay.Headers s b.margin b.pos m p (UInt64.ofNat z.e.clock.slot) 0
  owner : key m 42 = o.account.key
  stack : 240+mode.cost+368 < s.stackSp.toNat
  below : s.stackSp.toNat ≤ ctx.toNat
  scratch : ctx.toNat+432 ≤ (AccountView.keyPtr b.margin).toNat
  record : (AccountView.dataPtr b.pos).toNat+157 ≤ (AccountView.dataPtr b.record).toNat
  ledger : (AccountView.dataPtr b.record).toNat+124 ≤ (AccountView.dataPtr b.ledger).toNat
  capLo : (AccountView.dataPtr b.pos).toNat+157 ≤ (AccountView.dataPtr b.layout+56).toNat
  capHi : (AccountView.dataPtr b.layout+56).toNat+8 ≤ (AccountView.dataPtr b.record).toNat
  distinct : different keys.settlement mode
  separate : 0 < due x → ∀ pool q t, RiskWire.lookup z.xs keys.settlement = some pool →
    Collect.shard ctx (AccountView.dataPtr b.pos+53) s = .ok q t → clear q mode

abbrev RowPost (s t : SvmState) (b : Slots) (ctx : Ptr) (z : Plan) (p l : Raw)
    (keys : RiskWire.Keys) (x : Row) (st out : Cross.Stage) :=
  ReleaseCollectRow.Post s t ctx (AccountView.dataPtr b.pos) (ctx+160) (AccountView.dataPtr b.ledger)
    z.domain.account.key p l z.xs keys x st out

structure Frame (s t : SvmState) (b : Slots) (ctx : Ptr) (mode : Mode) : Prop where
  depth : t.stackSp.toNat ≤ s.stackSp.toNat
  room : 240+mode.cost < t.stackSp.toNat
  align : t.stackSp.toNat % 8 = 0
  clock : t.slot = s.slot
  before : ∀ j : Ptr, ctx.toNat+240 ≤ j.toNat → j.toNat < (AccountView.dataPtr b.pos).toNat → t.mem j = s.mem j
  after : ∀ j : Ptr, (AccountView.dataPtr b.pos).toNat+157 ≤ j.toNat →
    j.toNat < (AccountView.dataPtr b.ledger).toNat → t.mem j = s.mem j
  pages : ∀ j : Ptr, (AccountView.dataPtr b.ledger).toNat+76 ≤ j.toNat →
    (∀ q : Ptr, clear q mode → (AccountView.dataPtr b.ledger).toNat+76 ≤ q.toNat →
      j.toNat < q.toNat+48 ∨ q.toNat+88 ≤ j.toNat) → t.mem j = s.mem j

variable {st : Cross.Stage}
theorem frame (h : Input s b ctx z mode o m p l keys x)
    (r : RowPost s t b ctx z p l keys x st out) (start : st.logs = []) : Frame s t b ctx mode := by
  have level := r.level
  have align := h.headers.align
  have stack := h.stack
  have clock : t.slot = s.slot := congrArg (fun q => q.2.1) r.trace
  have limit := (AccountView.keyPtr b.margin).toNat_lt
  have low := h.scratch
  have first := h.headers.firstEnd
  have mid := h.cash.sep
  have pos := h.record
  have last := h.ledger
  have row : (ctx+160).toNat = ctx.toNat+160 := u64_add_ofNat_toNat_noWrap (k := 160) (by omega)
  rcases r.effects with ⟨_,rfl,keep⟩ | ⟨pos,pool,seq,acc,sel,_,⟨w,hit⟩,ord,rfl,_,keep⟩
  · simp only [start,List.length_nil,Nat.mul_zero,Nat.add_zero] at level
    exact ⟨by omega,by omega,by omega,clock,fun j _ lt => keep j (by unfold inSpanNat;omega),
      fun j ge _ => keep j (by unfold inSpanNat;omega),fun j ge _ => keep j (by unfold inSpanNat;omega)⟩
  · simp only [CollectShardHost.stage,start,List.nil_append,List.length_cons,List.length_nil] at level
    refine ⟨by omega,by omega,by omega,clock,?_,?_,?_⟩
    · intro j ge lt
      exact keep j (by omega) (by unfold inSpanNat;omega) (by unfold CollectLedgerFrame.Outside;omega) (by omega)
    · intro j ge lt
      exact keep j (by omega) (by unfold inSpanNat;omega) (by unfold CollectLedgerFrame.Outside;omega) (by omega)
    · intro j ge ex
      exact keep j (by omega) (by unfold inSpanNat;omega) (by unfold CollectLedgerFrame.Outside;omega)
        (ex _ (h.separate pos pool _ w sel hit) ord)

end Program.ReleaseFlow
