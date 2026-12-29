import ReleaseChargeLedger

namespace Program.ReleaseCollectRow
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Portfolio
open CollectTable ReleaseSlot ReleaseQuote ReleasePool CollectShardHost
variable {s t u v y : SvmState} {ctx pp row lp acc seq : Ptr} {p pool : Raw} {x : Row}
    {f : Custody.State} {e : Env} {domain : Key} {xs : List Raw} {keys : RiskWire.Keys}
    {used : List Key} {st out : Cross.Stage}

/-! The row runs before migration. Its account-use check is against the
original table. The host may have already written disjoint tick pages. -/
def riskKeys (k : RiskWire.Keys) (used : List Key) := k.state :: k.risk :: used

structure Free (s : SvmState) (ctx pp row lp : Ptr) (p : Raw) (xs : List Raw)
    (used : List Key) (x : Row) : Prop where
  empty : due x = 0
  cell : CollectProgress.SlotData s row x
  data : BytesAt s pp p.data
  size : p.data.length = 157
  gap : ctx.toNat+160 ≤ row.toNat
  low : row.toNat+80 ≤ pp.toNat
  high : pp.toNat+157 ≤ lp.toNat
  noCharge : s.readU64 (ctx+144) = 0
  table : CollectView.View s ctx xs used

structure Ready (s : SvmState) (ctx pp row lp : Ptr) (e : Env) (domain : Key)
    (p l : Raw) (xs : List Raw) (keys : RiskWire.Keys) (used : List Key) (x : Row) : Prop where
  ledger : BytesAt s lp l.data
  size : l.data.length = 76
  branch : Free s ctx pp row lp p xs (riskKeys keys used) x ∨
    ∃ f, Input s ctx pp row lp e domain p xs keys (riskKeys keys used) x f

def untouched (s y : SvmState) (pp row lp : Ptr) (q : Ptr) : Prop :=
  ∀ j : Ptr, row.toNat+80 ≤ j.toNat → ¬ inSpanNat pp 157 j → CollectLedgerFrame.Outside lp j →
    (j.toNat < q.toNat+48 ∨ q.toNat+88 ≤ j.toNat) → y.mem j = s.mem j

def changes (s y : SvmState) (ctx pp row lp : Ptr) (domain : Key) (p : Raw)
    (xs : List Raw) (keys : RiskWire.Keys) (x : Row) (st out : Cross.Stage) : Prop :=
  (due x = 0 ∧ out = {st with used := riskKeys keys st.used} ∧
    ∀ j : Ptr, ¬ inSpanNat pp 157 j → y.mem j = s.mem j) ∨
  (0 < due x ∧ ∃ pool seq acc, RiskWire.lookup xs keys.settlement = some pool ∧
    GovernInput.Image (input s) acc pool ∧
    (∃ t, Collect.shard ctx (pp+53) s = .ok (AccountView.dataPtr acc) t) ∧
    lp.toNat+76 ≤ (AccountView.dataPtr acc).toNat ∧
    out = stage domain p.account.key st keys x (ReleasePayment.credit x) pool seq ∧
    BytesAt y (AccountView.dataPtr acc) (updated pool (ReleasePayment.credit x) seq) ∧
    untouched s y pp row lp (AccountView.dataPtr acc))

structure Post (s y : SvmState) (ctx pp row lp : Ptr) (domain : Key) (p l : Raw)
    (xs : List Raw) (keys : RiskWire.Keys) (x : Row) (st out : Cross.Stage) : Prop where
  position : BytesAt y pp (settledPosition p x).data
  ledger : ReleaseLedger.Input y ctx lp l (ReleasePayment.credit x).atoms.toNat
  effects : changes s y ctx pp row lp domain p xs keys x st out
  trace : traceOf y = traceOf (OwnerTriple.logged s out.logs)
  level : y.stackSp.toNat + 368*out.logs.length = s.stackSp.toNat
  mask : ∀ z, Collect.finish ctx y = .ok () z ↔ Cross.accountSet xs out.used = true ∧ z = y

def host (e : Env) (domain : Key) (p : Raw) (st : Cross.Stage) (keys : RiskWire.Keys) (x : Row) :=
  Cross.credit e.runtime domain p.account.key st keys x (ReleasePayment.credit x)

theorem free {l : Raw} (h : Free s ctx pp row lp p xs (riskKeys keys st.used) x)
    (im : BytesAt s lp l.data) (sz : l.data.length = 76) (init : st.logs = []) (e : Env) (domain : Key) :
    ∃ y result, Collect.applyRow ctx (pp+53) row lp s = .ok () y ∧
      host e domain p st keys x = some result ∧ Post s y ctx pp row lp domain p l xs keys x st result := by
  have low := h.low
  have gap := h.gap
  have high := h.high
  have z : WideMemory.value s (row+48) = 0 := by rw [h.cell.debt,h.empty];rfl
  have zero : (ReleasePayment.credit x).atoms.toNat = 0 := by
    rw [ReleaseChargeLedger.amount,h.empty];rfl
  have fit := h.data.fits
  obtain ⟨y,copy,write,sp⟩ := copied h.data h.size (CollectCopy.bytes h.cell (by omega)) (by omega)
  have keep (j : Ptr) (ex : ¬ inSpanNat pp 157 j) := write.frame j (by rw [ReleaseSlot.size h.size];exact ex)
  have bits := CollectBits.read (s := s) (t := y) ctx (by omega)
    (fun j _ lt => keep j (by unfold inSpanNat;omega))
  have a := CollectWitness.sameBits (CollectWitness.seen h.table) bits
  have no : y.readU64 (ctx+144) = s.readU64 (ctx+144) := by
    have addr : (ctx+144).toNat = ctx.toNat+144 := u64_add_ofNat_toNat_noWrap (k := 144) (by omega)
    exact MemBytes.readU64_of_mem_eq (by omega) (fun j _ lt => keep j (by unfold inSpanNat;omega))
  rw [CollectCopy.free z]
  refine ⟨y,{st with used := riskKeys keys st.used},copy,
    CollectShardHost.free (show (ReleasePayment.credit x).pool = 0 from h.empty),
    write.data,?_,.inl ⟨h.empty,rfl,keep⟩,?_,?_,CollectMask.complete a.size h.table.cap h.table.distinct
      a.known a.tracked⟩
  · rw [zero]
    refine ⟨?_,sz,fun n => False.elim (n rfl),by rw [no,h.noCharge];rfl⟩
    exact FundEvent.move im (fun j ge _ => keep j (by unfold inSpanNat;omega))
  · simp [init,OwnerTriple.logged,write.quiet]
  · simp [init,sp]

end Program.ReleaseCollectRow
