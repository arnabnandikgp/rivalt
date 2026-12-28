import CollectLedgerFrame

namespace Program.CollectFundsEnd
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Portfolio
open CollectDistribution CollectCharge CollectSerialized CollectProgress CollectPair CollectMask CollectView
open CollectPrefix CollectRows CollectBudgetPass CollectBefore CollectPayEnd CollectPayPaid CashAccountsRead CashEntry CollectPrepare
open CollectFunding CollectPortfolioEnd
open CollectLedgerFrame

/-! Reconstruct the exact ledger and margin passed to the scalar
withdrawal. Collection never advances either sequence number. -/
def posted (raw : Raw) (bal : Balances) : Raw :=
  {raw with data := write64 (write64 raw.data 44 bal.funds.active) 60 bal.funds.settlement}

def settledMargin (st : Cross.Stage) (bal : Balances) : Raw :=
  {st.margin with data := write64 st.margin.data 83 bal.funds.cash}

variable {s t u : SvmState} {l j p : Ptr} {raw : Raw} {bal before : Balances}
    {b : Book} {q : CashWire.Input} {out : Cross.Stage} {a : Int}

theorem wordBytes (same : t.readU64 p = s.readU64 p)
    (lo : p.toNat ≤ j.toNat) (hi : j.toNat < p.toNat+8) : t.mem j = s.mem j := by
  let k := j.toNat-p.toNat
  have size : k < 8 := by unfold k;omega
  have fit := j.toNat_lt
  have pos : j = p+UInt64.ofNat k := UInt64.toNat_inj.mp (by
    rw [u64_add_ofNat_toNat_noWrap (by unfold k;omega)];unfold k;omega)
  have x := Output.word64 (s := t) (p := p) (congrArg UInt64.toNat same) k
    (by rw [width];exact size)
  have y := Output.word64 (s := s) (p := p) rfl k (by rw [width];exact size)
  exact pos.symm ▸ x.trans y.symm

theorem reconstruct (im : BytesAt s l raw.data) (size : raw.data.length = 76)
    (fixed : Fixed s t l) (active : t.readU64 (l+44) = bal.funds.active)
    (pool : t.readU64 (l+60) = bal.funds.settlement) :
    BytesAt t l (posted raw bal).data := by
  have bound := im.fits
  have one : (l+44).toNat = l.toNat+44 := u64_add_ofNat_toNat_noWrap (k := 44) (by omega)
  have two : (l+60).toNat = l.toNat+60 := u64_add_ofNat_toNat_noWrap (k := 60) (by omega)
  let v := s.writeU64 (l+44) bal.funds.active
  have first : BytesAt v l (write64 raw.data 44 bal.funds.active) :=
    (StoreImage.word im 44 bal.funds.active (by omega)).data
  have len := length64 raw.data 44 bal.funds.active (by omega)
  have last := (StoreImage.word first 60 bal.funds.settlement (by omega)).data
  have endLen := length64 (write64 raw.data 44 bal.funds.active) 60 bal.funds.settlement (by omega)
  apply CollectLogFrame.transport last
  intro j ge lt
  change t.mem j = (v.writeU64 (l+60) bal.funds.settlement).mem j
  by_cases second : j.toNat < l.toNat+60 ∨ l.toNat+68 ≤ j.toNat
  · rw [MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)]
    by_cases start : j.toNat < l.toNat+44 ∨ l.toNat+52 ≤ j.toNat
    · unfold v
      rw [MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)]
      exact fixed j ge (by omega) ⟨start,second⟩
    · apply wordBytes (p := l+44) _ (by omega) (by omega)
      unfold v
      rw [active,SvmState.readU64_writeU64_same]
  · apply wordBytes (p := l+60) _ (by omega) (by omega)
    rw [pool,SvmState.readU64_writeU64_same]

theorem fromHeader {xs ys : Bytes} (same : xs.take 154 = ys.take 154) {i n : Nat}
    (fit : i+n ≤ 154) : Wire.read xs i n = Wire.read ys i n := by
  have part (zs : Bytes) : Wire.read (zs.take 154) i n = Wire.read zs i n := by
    simp only [Wire.read,List.drop_take,List.take_take,Nat.min_eq_left (by omega : n ≤ 154-i)]
  rw [← part,same,part]

theorem sequences (ok : Cross.collect before a = some bal) :
    bal.ledgerSeq = before.ledgerSeq ∧ bal.marginSeq = before.marginSeq := by
  simp [Cross.collect,guard,Option.bind_eq_some_iff] at ok
  obtain ⟨_,rfl⟩ := ok
  exact ⟨rfl,rfl⟩

theorem images (im : CashStore.Images s b.p l b.m raw before)
    (collect : Cross.collect before a = some bal)
    (len : out.margin.data.length = 1698) (front : out.margin.data.take 154 = b.m.data.take 154)
    (ma : BytesAt t b.p (settledMargin out bal).data) (la : BytesAt t l (posted raw bal).data) :
    CashStore.Images t b.p l (settledMargin out bal) (posted raw bal) bal ∧
    word (settledMargin out bal) 91 = word b.m 91 := by
  have size := im.ls
  have first := length64 raw.data 44 bal.funds.active (by omega)
  have last := length64 (write64 raw.data 44 bal.funds.active) 60 bal.funds.settlement (by omega)
  have left := length64 out.margin.data 83 bal.funds.cash (by omega)
  have readL (off : Nat) (le : off+8 ≤ 60 ∨ 68 ≤ off) :=
    disjoint64 (write64 raw.data 44 bal.funds.active) 60 bal.funds.settlement (by omega) off 8 le
  have readM (off : Nat) (lo : 91 ≤ off) (hi : off+8 ≤ 154) :
      word (settledMargin out bal) off = word b.m off := by
    simp only [settledMargin,word,disjoint64 out.margin.data 83 bal.funds.cash (by omega) off 8 (.inr lo),fromHeader front hi]
  obtain ⟨one,two⟩ := sequences collect
  refine ⟨⟨ma,la,left.trans len,last.trans (first.trans size),im.sep,?_,?_,?_,?_,?_,?_⟩,readM 91 (by decide) (by decide)⟩
  · simp only [word,settledMargin,read_write64 out.margin.data 83 bal.funds.cash (by omega),UInt64.ofNat_toNat]
  · simp only [word,posted,readL 44 (by decide),read_write64 raw.data 44 bal.funds.active (by omega),UInt64.ofNat_toNat]
  · rw [(Cross.collection_exact collect).2.1,← im.fees]
    simp only [posted,word,readL 52 (by decide),disjoint64 raw.data 44 bal.funds.active (by omega) 52 8 (by decide)]
  · simp only [posted,word,read_write64 (write64 raw.data 44 bal.funds.active) 60 bal.funds.settlement (by omega),UInt64.ofNat_toNat]
  · rw [one,← im.first]
    simp only [posted,word,readL 68 (by decide),disjoint64 raw.data 44 bal.funds.active (by omega) 68 8 (by decide)]
  · rw [two,← im.second,readM 101 (by decide) (by decide)]

variable {base : SvmState} {p0 : Slots} {count : Ptr}
    {ys : List Row} {cs : List Collection}

theorem paid (h : Plan b base s l q.amount ys a cs q.balances.funds)
    (im : CashStore.Images s b.p l b.m raw q.balances)
    (collect : Cross.collect q.balances a = some bal)
    (op : pay s b l a = .ok () t) (ok : hostRun b ys cs = some out) :
    CashStore.Images t b.p l (settledMargin out bal) (posted raw bal) bal ∧
    word (settledMargin out bal) 91 = word b.m 91 ∧ Front b.m out.margin := by
  obtain ⟨u,v,first,last,rfl⟩ := (CollectPayPaid.split h).mp op
  obtain ⟨_,rfl⟩ := (finished h first ok v).mp last
  have len := (effects h first ok).2.2
  have la := im.la.fits
  have ls := im.ls
  have ms := im.ms
  have sep := im.sep
  have host := ok
  rw [hostEq h] at host
  obtain ⟨alloc,fixed,head⟩ := CollectLedgerFrame.sweep h.ready (by
    change b.p.toNat + b.m.data.length ≤ l.toNat
    omega) (by omega) (enter im) first host
  rw [Nat.zero_add] at alloc
  have plan := h.ok.2
  rw [evaluate,im.cash] at plan
  have amount := (CollectFunding.available (f := q.balances.funds) plan).2
  obtain ⟨active,_,pool⟩ := CollectFunding.final collect amount alloc
  have ledger := reconstruct im.la im.ls fixed active pool
  have ma := (effects h first ok).2.1
  have write := StoreImage.word ma 83 (UInt64.ofNat a.toNat) (by omega)
  have cash := (Cross.collection_exact collect).1
  rw [← and_assoc]
  refine ⟨?_,head⟩
  apply images im collect len head.header
  · rw [← cash,Int.toNat_natCast,UInt64.ofNat_toNat] at write
    rw [← cash,Int.toNat_natCast,UInt64.ofNat_toNat]
    exact write.data
  · exact CollectLogFrame.transport ledger (fun j ge _ => write.frame j
      (by rw [length64 _ _ _ (by omega)];unfold inSpanNat;omega))

theorem receipt {y : SvmState} (occ : Occupied s p0 b count) (h : Ordinary b q)
    (ready : RowsReady s p0 b q)
    (im : CashStore.Images s b.p (AccountView.dataPtr p0.l) b.m raw q.balances)
    (op : CashRoute.portfolio p0 q.amount count s = .ok () y)
    (ok : prepare b q = some (bal,out)) :
    CashStore.Images y b.p (AccountView.dataPtr p0.l) (settledMargin out bal) (posted raw bal) bal ∧
    word (settledMargin out bal) 91 = word b.m 91 ∧
    Front b.m out.margin ∧ (∃ a, Cross.collect q.balances a = some bal) ∧
    traceOf y = traceOf (OwnerTriple.logged s out.logs) ∧ Cross.accountSet b.xs out.used = true := by
  obtain ⟨rs,v,cs,t,u,pre,run⟩ := CollectBefore.committed occ op
  have spec := CollectPortfolioEnd.plan occ ready pre
  obtain ⟨stage,admitted⟩ := (decision spec).mp ⟨_,run⟩
  obtain ⟨afterBal,collect⟩ := CollectPrepare.collect h spec.ok
  have host : prepare b q = some (afterBal,stage) :=
    (equivalent occ h).mpr ⟨pre.2.1,rs,v,cs,spec.ok,collect,admitted⟩
  rw [ok] at host
  cases host
  have stable := (CollectHandoff.fixed pre occ).2.2.2.1
  have above := occ.inputs.above
  have sep := im.sep
  have initial : CashStore.Images u b.p (AccountView.dataPtr p0.l) b.m raw q.balances :=
    ⟨CollectLogFrame.transport im.ma (fun j ge _ => stable j (by omega)),
      CollectLogFrame.transport im.la (fun j ge _ => stable j (by omega)),im.ms,im.ls,sep,
      im.cash,im.active,im.fees,im.pool,im.first,im.second⟩
  obtain ⟨funds,held,front⟩ := paid (q := q) spec initial collect run admitted.1
  exact ⟨funds,held,front,⟨v,collect⟩,(CollectPortfolioEnd.receipt occ h ready op ok).2⟩

end Program.CollectFundsEnd
