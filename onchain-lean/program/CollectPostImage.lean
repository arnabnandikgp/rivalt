import CollectRowReceipt

namespace Program.CollectPostImage
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents GovernInput CollectTable CollectView CollectVisit Portfolio CollectShardCheck CollectCharge CollectDistribution
open CollectApply CollectLogFrame CollectProgress CollectSerialized WideMemory FundBuffer CollectCarry CollectShard CollectShardHost

/-! Recover the full 88-byte pool image. Its 48-byte header comes
from the original record and its last 40 bytes from the three writes. -/
variable {s t u v : SvmState} {ctx a r l p seq : Ptr} {m pool : Raw} {i : Nat}
    {domain account : Key} {x : Row} {total prior : Nat} {f : Custody.State}

theorem header (h : CollectCredit.Effect s v ctx r l p seq total prior (due x).toNat f)
    (layout : CollectQuote.Layout ctx r l p) (im : BytesAt s p pool.data) :
    Output.Span v p (pool.data.take 48) := by
  obtain ⟨a,b,c,e⟩ := layout
  obtain ⟨w,first,last⟩ := h.history
  intro j hj
  rw [List.length_take] at hj
  have off : (p+UInt64.ofNat j).toNat = p.toNat+j := u64_add_ofNat_toNat_noWrap (by omega)
  rw [last.keep _ (by omega),first.keep _ (by omega) (by omega) (by omega) (by omega),
    im.data _ (by omega),List.getElem_take]

theorem written (h : CollectCredit.Effect s v ctx r l p seq total prior (due x).toNat f)
    (layout : CollectQuote.Layout ctx r l p) (im : BytesAt s p pool.data)
    (sz : pool.data.length = 88) :
    BytesAt v p (updated pool (paymentAt total prior x) seq) := by
  have hi := layout.fits
  have a : (p+48).toNat = p.toNat+48 := u64_add_ofNat_toNat_noWrap (k := 48) (by omega)
  have b : (p+64).toNat = p.toNat+64 := u64_add_ofNat_toNat_noWrap (k := 64) (by omega)
  have c := WideMemory.bytes v (p+48) (by unfold WideMemory.Fits;omega)
  have d := WideMemory.bytes v (p+64) (by unfold WideMemory.Fits;omega)
  have one : WideMemory.value s (p+48) = Wire.read pool.data 48 16 :=
    WideMemory.read im 48 (by omega)
  have two : WideMemory.value s (p+64) = Wire.read pool.data 64 16 :=
    WideMemory.read im 64 (by omega)
  rw [h.pool,one] at c
  rw [h.dust,two] at d
  have cd := Output.join (n := 16) (width ..) c.data (by
    rw [UInt64.add_assoc];exact d.data)
  have tail := Output.join (n := 32) (by simp [width]) cd
    (by rw [UInt64.add_assoc];exact Output.word64 (congrArg UInt64.toNat h.counter))
  have front := CollectPostImage.header h layout im
  have all := Output.join (n := 48) (by simp [sz]) front tail
  unfold CollectShardHost.updated Wire.put
  rw [List.drop_of_length_le (by simp [sz,width]),List.append_nil]
  simp only [funds,residue,paymentAt,Int.toNat_natCast]
  exact ⟨by simp [sz,width];omega,all⟩

theorem result (h : Applied s t ctx a r l p seq m i domain account x total prior f)
    (layout : CollectQuote.Layout ctx r l p) (im : BytesAt s p pool.data)
    (sz : pool.data.length = 88) (margin : Margin s a r l m) (low : s.stackSp.toNat ≤ ctx.toNat)
    (bound : 154+96*i+76 ≤ m.data.length) :
    let y := paymentAt total prior x
    BytesAt t p (CollectShardHost.updated pool y seq) ∧
    BytesAt t a (Cross.updateSlot m i (settled x)).data ∧
    CollectFunding.Allocation t l f (prior+(due x).toNat) ∧
    CollectDebit.Paid t ctx (prior+(due x).toNat) ∧
    traceOf t = traceOf (OwnerTriple.logged s
      [Cross.collectionLog domain account x y seq (funds pool y) (residue pool y)]) := by
  obtain ⟨u,receipt,out⟩ := h.effects
  obtain ⟨v,eff,stable⟩ := receipt.changes
  have bytes := written eff layout im sz
  obtain ⟨a1,a2,a3,a4⟩ := layout
  have start := margin.low
  have stop := margin.high
  have lenEq : (Cross.updateSlot m i (settled x)).data.length = m.data.length := by
    simp only [Cross.updateSlot,Wire.put,Cross.enc,List.length_append,List.length_take,
      List.length_drop,width]
    omega
  have same (j : Ptr) (ge : ctx.toNat ≤ j.toNat) (ex : j.toNat < a.toNat ∨ l.toNat ≤ j.toNat) :
      t.mem j = v.mem j :=
    (out.frame j (by unfold inSpanNat;omega)).trans (stable _ (by omega))
  have word (off : Nat) (le : off ≤ 60) :
      t.readU64 (l+UInt64.ofNat off) = v.readU64 (l+UInt64.ofNat off) := by
    have pos : (l+UInt64.ofNat off).toNat = l.toNat+off := u64_add_ofNat_toNat_noWrap (by omega)
    exact MemBytes.readU64_of_mem_eq (by omega) (fun j ge _ => same _ (by omega) (by omega))
  have paid : t.readU64 (ctx+144) = v.readU64 (ctx+144) := by
    have pos : (ctx+144).toNat = ctx.toNat+144 := u64_add_ofNat_toNat_noWrap (k := 144) (by omega)
    exact MemBytes.readU64_of_mem_eq (by omega) (fun j ge lt => same _ (by omega) (by omega))
  have pos : (ctx+128).toNat = ctx.toNat+128 := u64_add_ofNat_toNat_noWrap (k := 128) (by omega)
  have ticks : WideMemory.value t (ctx+128) = WideMemory.value v (ctx+128) :=
    WideMemory.unchanged (by unfold WideMemory.Fits;omega) (fun j ge lt => same _ (by omega) (by omega))
  have w : t.readU64 (l+44) = v.readU64 (l+44) := word 44 (by decide)
  have b : t.readU64 (l+60) = v.readU64 (l+60) := word 60 (by decide)
  have principal : WideMemory.value s (p+48) = Wire.read pool.data 48 16 :=
    WideMemory.read im 48 (by omega)
  have dust : WideMemory.value s (p+64) = Wire.read pool.data 64 16 :=
    WideMemory.read im 64 (by omega)
  have log := h.trace
  rw [CollectLogged.event,principal,dust] at log
  refine ⟨CollectLogFrame.transport bytes (fun j ge _ => same j (by omega) (by omega)),out.data,
    ⟨by rw [w,eff.ledger.active],(word 52 (by decide)).trans eff.ledger.fees,
      by rw [b,eff.ledger.settlement]⟩,⟨ticks.trans eff.price.ticks,by rw [paid,eff.price.charged]⟩,?_⟩
  simpa only [funds,residue,paymentAt,Int.toNat_natCast] using log

end Program.CollectPostImage
