import ReleaseFlowBank

namespace Program.ReleaseFlowWrite
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Portfolio
open ReleaseSlot ReleaseRoute ReleaseBranch TickPath
variable {s t u v y : SvmState} {ctx n left right seq rev : Ptr} {o m p l pool ledger : Raw} {x : Row}
    {b : Slots} {z : Plan} {mode : Mode} {keys : RiskWire.Keys} {out : Cross.Stage}
    {change : Venue.Tick.Change} {a dest : Site} {cap : Ptr}

open ReleaseFlowBank CollectShardHost

def poolChange (s u : SvmState) (b : Slots) (z : Plan) (mode : Mode) (keys : RiskWire.Keys)
    (x : Row) (out : Cross.Stage) :=
  if due x = 0 then RiskWire.lookup out.remaining keys.settlement = RiskWire.lookup z.xs keys.settlement
  else ∃ pool acc k, RiskWire.lookup z.xs keys.settlement = some pool ∧
    GovernInput.Image (CollectTable.input s) acc pool ∧
    (AccountView.dataPtr b.ledger).toNat+76 ≤ (AccountView.dataPtr acc).toNat ∧
    ReleaseFlow.clear (AccountView.dataPtr acc) mode ∧
    RiskWire.lookup out.remaining keys.settlement =
      some {pool with data := updated pool (ReleasePayment.credit x) k} ∧
    BytesAt u (AccountView.dataPtr acc) (updated pool (ReleasePayment.credit x) k)

def protects (s : SvmState) (b : Slots) (z : Plan) (keys : RiskWire.Keys) (x : Row) (j : Ptr) :=
  ¬ inSpanNat (AccountView.dataPtr b.record) 124 j ∧
  ¬ inSpanNat (AccountView.dataPtr b.margin) 1698 j ∧
  ¬ inSpanNat (AccountView.dataPtr b.pos) 157 j ∧
  ¬ inSpanNat (AccountView.dataPtr b.ledger) 76 j ∧
  (0 < due x → ∀ pool acc, RiskWire.lookup z.xs keys.settlement = some pool →
    GovernInput.Image (CollectTable.input s) acc pool →
    j.toNat < (AccountView.dataPtr acc).toNat+48 ∨ (AccountView.dataPtr acc).toNat+88 ≤ j.toNat)

open ReleaseFlow ReleaseReorder ReleaseFlowTail
variable (h : Input s b ctx z mode o m p l keys x)
    (r : ReleaseFlowTail.Post s u b ctx n left right z mode o m p l keys x change out seq rev ledger)
include h r

omit r in
theorem keep {t : SvmState} (row : RowPost s t b ctx z p l keys x (migrated change m) out)
    (last : ReleaseEnd.Post t u b ctx n left right z mode o m (settledPosition p x) l
      (ReleasePayment.credit x).atoms.toNat change seq rev ledger)
    (j : Ptr) (above : ctx.toNat+432 ≤ j.toNat) (page : mode.outside j)
    (rec : ¬ inSpanNat (AccountView.dataPtr b.record) 124 j)
    (ma : ¬ inSpanNat (AccountView.dataPtr b.margin) 1698 j)
    (ip : ¬ inSpanNat (AccountView.dataPtr b.pos) 157 j)
    (cash : ¬ inSpanNat (AccountView.dataPtr b.ledger) 76 j) : u.mem j = t.mem j := by
  have le := (frame h row rfl).depth
  have lo := h.below
  have lt := j.toNat_lt
  have pos : (ctx+328+19).toNat = ctx.toNat+347 := by
    rw [UInt64.add_assoc,show (328 : Ptr)+19 = 347 by decide]
    exact u64_add_ofNat_toNat_noWrap (k := 347) (by omega)
  exact last.keep j (by omega) page (by unfold inSpanNat;omega) rec ma ip cash

theorem fixed (j : Ptr) (above : ctx.toNat+432 ≤ j.toNat) (page : mode.outside j)
    (ex : protects s b z keys x j) : u.mem j = s.mem j := by
  obtain ⟨t,row,last⟩ := r.progress
  obtain ⟨rec,ma,ip,cash,pool⟩ := ex
  apply (keep h row last j above page rec ma ip cash).trans
  rcases row.effects with ⟨_,_,k⟩ | ⟨pos,raw,_,acc,sel,im,_,_,_,_,k⟩
  · exact k j ip
  · have bound := j.toNat_lt
    have ptr : (ctx+160).toNat = ctx.toNat+160 := u64_add_ofNat_toNat_noWrap (k := 160) (by omega)
    exact k j (by omega) ip (by unfold CollectLedgerFrame.Outside;unfold inSpanNat at cash;omega)
      (pool pos raw acc sel im)

theorem poolImage : poolChange s u b z mode keys x out := by
  obtain ⟨t,row,last⟩ := r.progress
  have same := (ReleaseReorder.order h.members h.distinct last.migration).2
  have low := h.scratch
  have first := h.headers.firstEnd
  have mid := h.cash.sep
  have orderRec := h.record
  have led := h.ledger
  have prev := row
  unfold poolChange
  rcases row.effects with ⟨zero,rfl,_⟩ | ⟨pos,raw,k,acc,sel,im,⟨w,hit⟩,ord,rfl,data,_⟩
  · rw [ite_eq_left zero];exact same
  · have apart := h.separate pos raw _ w sel hit
    rw [ite_eq_right (by omega)]
    refine ⟨raw,acc,k,sel,im,ord,apart,?_,FundEvent.move data ?_⟩
    · rw [lookup]
      simp [migrated,same,sel,(RiskWire.lookup_bound sel).2]
    · intro j ge lt
      have len : (updated raw (ReleasePayment.credit x) k).length ≤ 88 := by
        simp only [updated,Wire.put,List.length_append,List.length_take,width,List.length_drop]
        have sz : raw.data.length = 88 := by
          rcases h.row.branch with no | ⟨_,paid⟩
          · exact False.elim (by have := no.empty;omega)
          · exact paid.size _ sel
        omega
      exact keep h prev last j (by omega) (outside h apart ge (by omega))
        (by unfold inSpanNat;omega) (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)
        (by unfold inSpanNat;omega)

end Program.ReleaseFlowWrite
