import CollectPoolLocator

namespace Program.CollectPoolSweep
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Portfolio
open CollectDistribution CollectCharge CollectSerialized CollectProgress CollectPair CollectMask CollectView
open CollectPrefix CollectRows CollectBudgetPass CollectBefore CollectPayEnd CollectPayPaid CashAccountsRead CashEntry CollectPrepare
open CollectFunding CollectPortfolioEnd
open CollectTable CollectSearch CollectVisit
open CollectLedgerFrame CollectFundsEnd
open CollectPoolLocator

/-! A cursor, the remaining records and the input bytes outside
the margin, ledger and pool payloads travel together. -/
structure Bank (d : Layout) (s : SvmState) (ctx : Ptr) (st : Cross.Stage) : Prop where
  positions : Located d.ptr (s.readU64 (ctx+152)) st.remaining
  sizes : Sized d st.remaining
  bytes : Data d s st.remaining

def Protected (d : Layout) (a l j : Ptr) :=
  0x400000000 ≤ j.toNat ∧ ¬ inSpanNat a 1698 j ∧ CollectLedgerFrame.Outside l j ∧
    ∀ k, d.size k = 88 → j.toNat < (d.ptr k).toNat+48 ∨ (d.ptr k).toNat+88 ≤ j.toNat

def Frame (d : Layout) (s t : SvmState) (a l : Ptr) :=
  ∀ j : Ptr, Protected d a l j → t.mem j = s.mem j

variable {s t u : SvmState} {ctx a r l : Ptr} {e : Env} {dir : RiskWire.Directory} {c : Context}
    {st out : Cross.Stage} {keys : RiskWire.Keys} {i total prior : Nat}
    {x : Row} {xs : List Row} {f : Custody.State}
variable {d : Layout}

theorem cursor {p seq : Ptr} {m : Raw} {domain account : Key}
    (fr : CollectView.Effect s u ctx 104)
    (h : CollectApply.Applied u t ctx a r l p seq m i domain account x total prior f)
    (lo : s.stackSp.toNat ≤ ctx.toNat) (gap : ctx.toNat+160 ≤ r.toNat)
    (sep : r.toNat+80 ≤ a.toNat) (layout : CollectQuote.Layout ctx r l p) :
    t.readU64 (ctx+152) = s.readU64 (ctx+152) := by
  obtain ⟨u',recpt,write⟩ := h.effects
  obtain ⟨v,eff,stable⟩ := recpt.changes
  obtain ⟨w,pending,post⟩ := eff.history
  have dep := fr.level
  have left := layout.ledger
  have right := layout.pool
  have fit := layout.fits
  have off : (ctx+152).toNat = ctx.toNat+152 := u64_add_ofNat_toNat_noWrap (k := 152) (by omega)
  apply MemBytes.readU64_of_mem_eq (by omega)
  intro j ge lt
  exact (write.frame j (by unfold inSpanNat;omega)).trans ((stable j (by omega)).trans
    ((post.keep j (by omega)).trans ((pending.keep j (by omega) (by omega) (by omega) (by omega)).trans
      (fr.keep j (by omega) (by omega)))))

theorem step (bank : Bank d s ctx st) (base : l.toNat+76 ≤ d.base)
    (low : 0x400000000 ≤ a.toNat) (sep : a.toNat+1698 ≤ l.toNat)
    (room : r.toNat+80 ≤ 0x400000000) (gap : ctx.toNat+160 ≤ r.toNat)
    (len : st.margin.data.length = 1698)
    (h : CollectPair.Inputs s ctx a r l e c st keys i x total prior f)
    (op : CollectPair.source s ctx a r l i = .ok () t)
    (ok : host e c st keys x total prior = some out) :
    Bank d t ctx (CollectSeries.project out i (paymentAt total prior x)) ∧ Frame d s t a l := by
  rcases h with flat | ⟨used,row⟩
  · obtain ⟨v,run,write,_⟩ := CollectPair.free flat ctx l
    rw [op] at run
    cases run
    have bound := flat.room
    have size : (Cross.updateSlot st.margin i (settled x)).data.length = 1698 := by
      simp only [Cross.updateSlot,Wire.put,Cross.enc,List.length_append,List.length_take,List.length_drop,width]
      omega
    have ptr : t.readU64 (ctx+152) = s.readU64 (ctx+152) := by
      have off : (ctx+152).toNat = ctx.toNat+152 := u64_add_ofNat_toNat_noWrap (k := 152) (by omega)
      exact MemBytes.readU64_of_mem_eq (by omega) (fun j _ lt =>
        write.frame j (by unfold inSpanNat;omega))
    rw [host,CollectShardHost.free (CollectDistribution.empty total prior x flat.empty).1] at ok
    cases ok
    refine ⟨⟨by rw [ptr];exact bank.positions,bank.sizes,?_⟩,
      fun j hj => write.frame j (by rw [size];exact hj.2.1)⟩
    intro z hz
    change z ∈ st.remaining at hz
    apply CollectLogFrame.transport (bank.bytes z hz)
    intro j ge lt
    have sz := bank.sizes z hz
    have above := d.low z.account.key (by omega)
    exact write.frame j (by rw [size];unfold inSpanNat;omega)
  have pos : 0 < (paymentAt total prior x).pool := by
    have := row.before.quote.pos
    change 0 < due x
    omega
  obtain ⟨pool,seq,sel,valid,fit,eq⟩ := (CollectShardHost.paid pos out).mp ok
  obtain ⟨acc,v,y,run,im,_,fr,found,applied⟩ := CollectRowReceipt.posted row sel valid fit
  unfold CollectPair.source at op
  rw [op] at run
  cases run
  have size := row.size _ sel
  have layout := (CollectCarry.position row.before fr im size valid
    (CollectRowReceipt.incoming row fr im sel)).layout
  have space := row.before.space
  have ptr := resolve row.view bank.positions (by omega) row.address sel found
  have same := cursor fr applied row.before.below gap row.before.margin.low layout
  have keep := CollectLedgerFrame.paid fr applied row.before.below gap row.before.bound
  have level := fr.level
  have lo := row.before.below
  obtain ⟨margin,_⟩ := CollectCarry.move row.before fr (by have := layout.pool; have := layout.fits;omega)
  have post := (CollectPostImage.result applied layout (pool := pool) ⟨im.bytes.fits,im.bytes.data⟩ size
    margin (by omega) row.before.bound).1
  rw [ptr] at keep post
  have hit := RiskWire.lookup_bound sel
  have sz : d.size keys.settlement = 88 := by rw [← hit.2,bank.sizes _ hit.1,size]
  have fitSize : d.size keys.settlement =
      (CollectShardHost.updated pool (paymentAt total prior x) seq).length := by
    rw [sz];simp [CollectShardHost.updated,Wire.put,width,size]
  obtain ⟨loc,sizes⟩ := changed bank.positions bank.sizes fitSize
  subst out
  refine ⟨⟨by rw [same];exact loc,sizes,updated bank.bytes bank.sizes sz post ?_⟩,?_⟩
  · intro j ge except
    exact keep j (by omega) (by unfold inSpanNat;omega) ⟨by omega,by omega⟩ except
  · rintro j ⟨ge,except,ledger,other⟩
    exact keep j (by omega) (by rw [len];exact except) ledger (other _ sz)

theorem all (bank : Bank d s ctx st) (base : l.toNat+76 ≤ d.base)
    (low : 0x400000000 ≤ a.toNat) (sep : a.toNat+1698 ≤ l.toNat)
    (room : r.toNat+80*xs.length ≤ 0x400000000) (gap : ctx.toNat+160 ≤ r.toNat)
    (len : st.margin.data.length = 1698)
    (h : CollectSweep.Ready ctx a l e dir c f total s st r i prior xs)
    (op : CollectSweep.applyAll s ctx a r l i xs.length = .ok () t)
    (ok : CollectSeries.run e dir c st i total prior xs = some out) :
    Bank d t ctx out ∧ Frame d s t a l := by
  induction xs generalizing s st r i prior with
  | nil =>
    rw [CollectSeries.empty] at ok
    change SvmStep.ok () s = _ at op
    cases op
    cases ok
    exact ⟨bank,fun _ _ => rfl⟩
  | cons x xs ih =>
    obtain ⟨keys,lookup,input,more⟩ := h
    rw [List.length_cons,CollectSweep.next] at op
    rw [CollectSeries.next lookup,Option.bind_eq_some_iff] at ok
    obtain ⟨u,first,last⟩ := op
    obtain ⟨mid,credit,rest⟩ := ok
    rw [List.length_cons] at room
    have off : (r+80).toNat = r.toNat+80 := u64_add_ofNat_toNat_noWrap (k := 80) (by omega)
    obtain ⟨next,one⟩ := step bank base low sep (by omega) gap len input first credit
    have size := (CollectLedgerFrame.header input credit).1.trans len
    obtain ⟨result,two⟩ := ih next (by omega) (by omega) size (more _ _ first credit) last rest
    exact ⟨result,fun j hj => (two j hj).trans (one j hj)⟩

variable {b : Book} {p : Slots} {count : Ptr} {q : CashWire.Input}
    {bal : Balances} {raw : Raw} {y : SvmState} {amount : Ptr}
    {v : Int} {cs : List Collection}

structure Buffers (d : Layout) (s : SvmState) (p : Slots) (b : Book) : Prop where
  base : (AccountView.dataPtr p.l).toNat+76 ≤ d.base
  sep : b.p.toNat+1698 ≤ (AccountView.dataPtr p.l).toNat
  positions : ∀ tok, Entry s p.tok tok → Located d.ptr (following p.tok tok) b.xs
  sizes : Sized d b.xs

theorem initial (buffers : Buffers d s p b) (occ : Occupied s p b count)
    (pre : Before s t u p b amount xs v cs) :
    Bank d u b.ctx (CollectPayEnd.start b) := by
  obtain ⟨start,_,_,mem⟩ := pre
  obtain ⟨tok,entry,cursor⟩ := start.cursor
  have cap : positions b ≤ 16 := occ.inputs.cap
  have space := occ.inputs.space
  have low := occ.inputs.low
  have level := start.frame.level
  have loc : b.ctx.toNat+1440 = s.stackSp.toNat := by
    rw [occ.inputs.ctx];exact CollectAllocate.position (by omega)
  have off : (b.ctx+152).toNat = b.ctx.toNat+152 := u64_add_ofNat_toNat_noWrap (k := 152) (by omega)
  have same : u.readU64 (b.ctx+152) = t.readU64 (b.ctx+152) := by
    apply MemBytes.readU64_of_mem_eq (by omega)
    intro j ge lt
    refine mem.keep _ (by omega) ⟨by omega,by omega,?_⟩
    intro k hk
    have step : (cell b k).toNat = b.ctx.toNat+(160+80*k) := u64_add_ofNat_toNat_noWrap (by omega)
    unfold inSpanNat
    omega
  have place : Located d.ptr (u.readU64 (b.ctx+152)) b.xs := by
    rw [same,cursor];exact buffers.positions tok entry
  exact ⟨place,buffers.sizes,original mem.site.view.tab place⟩

theorem receipt (buffers : Buffers d s p b) (occ : Occupied s p b count) (h : Ordinary b q)
    (ready : RowsReady s p b q) (op : CashRoute.portfolio p q.amount count s = .ok () y)
    (ok : prepare b q = some (bal,out)) :
    Sized d out.remaining ∧ Data d y out.remaining ∧ Frame d s y b.p (AccountView.dataPtr p.l) := by
  obtain ⟨rs,v,cs,t,u,pre,run⟩ := CollectBefore.committed occ op
  have spec := CollectPortfolioEnd.plan occ ready pre
  obtain ⟨stage,admitted⟩ := (decision spec).mp ⟨_,run⟩
  obtain ⟨afterBal,collect⟩ := CollectPrepare.collect h spec.ok
  have host : prepare b q = some (afterBal,stage) :=
    (equivalent occ h).mpr ⟨pre.2.1,rs,v,cs,spec.ok,collect,admitted⟩
  rw [ok] at host
  cases host
  obtain ⟨w,z,first,last,rfl⟩ := (CollectPayPaid.split spec).mp run
  obtain ⟨_,rfl⟩ := (finished spec first admitted.1 z).mp last
  obtain ⟨_,margin,len⟩ := effects spec first admitted.1
  have start := initial buffers occ pre
  have yes := admitted.1
  rw [hostEq spec] at yes
  have cap := spec.init.cap
  have hi := spec.init.limit
  have size := spec.ok.1.size
  have pos : (b.ctx+160).toNat = b.ctx.toNat+160 := u64_add_ofNat_toNat_noWrap (k := 160) (by omega)
  obtain ⟨bank,keep⟩ := all start buffers.base occ.inputs.above buffers.sep
    (by rw [size];omega) (by omega) occ.inputs.size spec.ready first yes
  have stable := (CollectHandoff.fixed pre occ).2.2.2.1
  have write := StoreImage.word margin 83 (UInt64.ofNat v.toNat) (by omega)
  have full := (length64 out.margin.data 83 (UInt64.ofNat v.toNat) (by omega)).trans len
  refine ⟨bank.sizes,?_,fun j hj => (write.frame j (by rw [full];exact hj.2.1)).trans
    ((keep j hj).trans (stable j hj.1))⟩
  intro a ha
  apply CollectLogFrame.transport (bank.bytes a ha)
  intro j ge lt
  have sz := bank.sizes a ha
  have above := d.low a.account.key (by omega)
  have lo := buffers.base
  have sep := buffers.sep
  exact write.frame j (by rw [full];unfold inSpanNat;omega)

end Program.CollectPoolSweep
