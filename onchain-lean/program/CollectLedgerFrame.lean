import CollectPortfolioEnd

namespace Program.CollectLedgerFrame
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Portfolio
open CollectDistribution CollectCharge CollectSerialized CollectProgress CollectPair CollectMask CollectView
open CollectPrefix CollectRows CollectBudgetPass CollectBefore CollectPayEnd CollectPayPaid CashAccountsRead CashEntry CollectPrepare
open CollectFunding CollectPortfolioEnd

/-! Carry the original ledger through both forms of collection. The
ledger sequence, header and posted fees are outside the two stores. -/
def Outside (l j : Ptr) :=
  (j.toNat < l.toNat+44 ∨ l.toNat+52 ≤ j.toNat) ∧
  (j.toNat < l.toNat+60 ∨ l.toNat+68 ≤ j.toNat)

def Fixed (s t : SvmState) (l : Ptr) :=
  ∀ j : Ptr, l.toNat ≤ j.toNat → j.toNat < l.toNat+76 → Outside l j → t.mem j = s.mem j

variable {s t u : SvmState} {ctx a r l : Ptr} {e : Env} {dir : RiskWire.Directory} {c : Context}
    {st out : Cross.Stage} {keys : RiskWire.Keys} {i total prior : Nat}
    {x : Row} {xs : List Row} {f : Custody.State}

theorem paid {p seq : Ptr} {m : Raw} {domain account : Key}
    (fr : CollectView.Effect s u ctx 104)
    (h : CollectApply.Applied u t ctx a r l p seq m i domain account x total prior f)
    (lo : s.stackSp.toNat ≤ ctx.toNat) (gap : ctx.toNat+160 ≤ r.toNat)
    (room : 154+96*i+76 ≤ m.data.length) :
    ∀ j : Ptr, r.toNat+80 ≤ j.toNat → ¬ inSpanNat a m.data.length j →
      Outside l j → (j.toNat < p.toNat+48 ∨ p.toNat+88 ≤ j.toNat) → t.mem j = s.mem j := by
  obtain ⟨u',recpt,write⟩ := h.effects
  obtain ⟨v',eff,stable⟩ := recpt.changes
  obtain ⟨w,pending,post⟩ := eff.history
  have dep := fr.level
  have len : (Cross.updateSlot m i (settled x)).data.length = m.data.length := by
    simp only [Cross.updateSlot,Wire.put,Cross.enc,List.length_append,List.length_take,List.length_drop,width]
    omega
  intro j ge except outside pool
  exact (write.frame j (by rw [len];exact except)).trans ((stable j (by omega)).trans
    ((post.keep j pool).trans ((pending.keep j (by omega) (by omega) outside.1 outside.2).trans
      (fr.keep j (by omega) (by omega)))))

theorem preserve (h : Allocation s l f prior) (limit : l.toNat+76 ≤ 2^64)
    (same : ∀ j : Ptr, l.toNat ≤ j.toNat → j.toNat < l.toNat+76 → t.mem j = s.mem j) :
    Allocation t l f prior := by
  have word (off : Nat) (le : off ≤ 68) :
      t.readU64 (l+UInt64.ofNat off) = s.readU64 (l+UInt64.ofNat off) := by
    have p : (l+UInt64.ofNat off).toNat = l.toNat+off := u64_add_ofNat_toNat_noWrap (by omega)
    exact MemBytes.readU64_of_mem_eq (by omega) (fun j ge lt => same _ (by omega) (by omega))
  exact ⟨(congrArg (fun z : Ptr => z.toNat + billed prior) (word 44 (by decide))).trans h.active,
    (word 52 (by decide)).trans h.fees,(congrArg UInt64.toNat (word 60 (by decide))).trans h.settlement⟩

theorem single (h : CollectPair.Inputs s ctx a r l e c st keys i x total prior f)
    (sep : a.toNat+st.margin.data.length ≤ l.toNat) (limit : l.toNat+76 ≤ 2^64)
    (alloc : Allocation s l f prior) (op : CollectPair.source s ctx a r l i = .ok () t)
    (ok : host e c st keys x total prior = some out) :
    Allocation t l f (prior+(due x).toNat) ∧ Fixed s t l := by
  rcases h with flat | ⟨used,row⟩
  · obtain ⟨u,run,write,_⟩ := CollectPair.free flat ctx l
    rw [op] at run
    cases run
    have room := flat.room
    have len : (Cross.updateSlot st.margin i (settled x)).data.length = st.margin.data.length := by
      simp only [Cross.updateSlot,Wire.put,Cross.enc,List.length_append,List.length_take,List.length_drop,width]
      omega
    have same (j : Ptr) (ge : l.toNat ≤ j.toNat) (_ : j.toNat < l.toNat+76) : t.mem j = s.mem j :=
      write.frame j (by rw [len];unfold inSpanNat;omega)
    rw [flat.empty,Int.toNat_zero,Nat.add_zero]
    exact ⟨preserve alloc limit same,fun j ge lt _ => same j ge lt⟩
  have pos : 0 < (paymentAt total prior x).pool := by
    have := row.before.quote.pos
    change 0 < due x
    omega
  obtain ⟨pool,seq,sel,valid,fit,eq⟩ := (CollectShardHost.paid pos out).mp ok
  obtain ⟨acc,u,y,run,im,_,fr,found,applied⟩ := CollectRowReceipt.posted row sel valid fit
  unfold CollectPair.source at op
  rw [op] at run
  cases run
  have layout := (CollectCarry.position row.before fr im (row.size _ sel) valid
    (CollectRowReceipt.incoming row sel found)).layout
  have keep := paid fr applied row.before.below row.before.gap row.before.bound
  have left := layout.ledger
  have right := layout.pool
  obtain ⟨_,_,_,_,_,_,_,_,amount,_⟩ := CollectRowFinal.receipt row ok op
  exact ⟨amount,fun j ge lt no => keep j (by omega) (by unfold inSpanNat;omega) no (by omega)⟩

structure Front (initial final : Raw) : Prop where
  header : final.data.take 154 = initial.data.take 154
  account : final.account = initial.account
  signer : final.signer = initial.signer
  executable : final.executable = initial.executable

theorem header (h : CollectPair.Inputs s ctx a r l e c st keys i x total prior f)
    (ok : host e c st keys x total prior = some out) :
    let m := (CollectSeries.project out i (paymentAt total prior x)).margin
    m.data.length = st.margin.data.length ∧ Front st.margin m := by
  have room : 154+96*i+76 ≤ st.margin.data.length := by
    rcases h with flat | ⟨_,row⟩
    · exact flat.room
    · exact row.before.bound
  have same := CollectSweep.unchanged (e := e) (c := c) (st := st) (keys := keys)
    (x := x) (total := total) (prior := prior) ok
  simp only [CollectSeries.project,same,Cross.updateSlot]
  have use (values : Bytes) (n : values.length = 48) :
      (Wire.put st.margin.data (154+96*i+28) values).length = st.margin.data.length ∧
      (Wire.put st.margin.data (154+96*i+28) values).take 154 = st.margin.data.take 154 := by
    have part := overwrite st.margin.data values (154+96*i+28) (by omega)
    have eq := congrArg (List.take 154) part.2.1
    simp only [List.take_take,Nat.min_eq_left (by omega : 154 ≤ 154+96*i+28)] at eq
    exact ⟨part.1,eq⟩
  have result := use (Cross.enc 16 (settled x).checkpoint ++ Cross.enc 16 (settled x).trading ++
    Cross.enc 16 (settled x).funding) (by simp [Cross.enc,width])
  exact ⟨result.1,result.2,rfl,rfl,rfl⟩

theorem sweep (h : CollectSweep.Ready ctx a l e dir c f total s st r i prior xs)
    (sep : a.toNat+st.margin.data.length ≤ l.toNat) (limit : l.toNat+76 ≤ 2^64)
    (alloc : Allocation s l f prior)
    (op : CollectSweep.applyAll s ctx a r l i xs.length = .ok () t)
    (ok : CollectSeries.run e dir c st i total prior xs = some out) :
    Allocation t l f (prior+(debt xs).toNat) ∧ Fixed s t l ∧
    Front st.margin out.margin := by
  induction xs generalizing s st r i prior with
  | nil =>
    rw [CollectSeries.empty] at ok
    change SvmStep.ok () s = _ at op
    cases op
    cases ok
    exact ⟨alloc,fun _ _ _ _ => rfl,rfl,rfl,rfl,rfl⟩
  | cons x xs ih =>
    obtain ⟨keys,lookup,input,more⟩ := h
    rw [List.length_cons,CollectSweep.next] at op
    rw [CollectSeries.next lookup,Option.bind_eq_some_iff] at ok
    obtain ⟨u,first,last⟩ := op
    obtain ⟨mid,credit,rest⟩ := ok
    obtain ⟨next,keep⟩ := single input sep limit alloc first credit
    obtain ⟨size,head⟩ := header input credit
    obtain ⟨final,still,front⟩ := ih (more _ _ first credit) (by rw [size];exact sep) next last rest
    have add : prior+(debt (x::xs)).toNat = prior+(due x).toNat+(debt xs).toNat := by
      have : 0 ≤ due x := Int.le_max_left _ _
      have := nonnegative xs
      rw [show debt (x::xs) = due x + debt xs from List.sum_cons]
      omega
    rw [add]
    exact ⟨final,fun j ge lt no => (still j ge lt no).trans (keep j ge lt no),front.header.trans head.header,
      front.account.trans head.account,front.signer.trans head.signer,front.executable.trans head.executable⟩

theorem enter {m ledger : Raw} {b : Balances} (im : CashStore.Images s a l m ledger b) :
    Allocation s l b.funds 0 := by
  have size := im.ls
  have zero : billed 0 = 0 := by decide
  have one : s.readU64 (l+44) = b.funds.active := (OwnerRead.wordAt im.la 44 (by omega)).trans im.active
  have two : s.readU64 (l+60) = b.funds.settlement := (OwnerRead.wordAt im.la 60 (by omega)).trans im.pool
  exact ⟨by rw [one,zero,Nat.add_zero],(OwnerRead.wordAt im.la 52 (by omega)).trans im.fees,
    by rw [two,zero,Nat.add_zero]⟩

end Program.CollectLedgerFrame
