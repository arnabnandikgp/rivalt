import CollectEffect

namespace Program.CollectCredit
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Portfolio WideMemory OwnerEvents CollectCeiling CollectCharge CollectDebit CollectCost CollectLedger CollectPost CollectFunding CollectQuote CollectPayment CollectEffect

/-! Prove the credit on the actual successful address path, including
the zero-increment case. The log call remains explicit. -/
variable {s t u v : SvmState} {ctx r l p seq slot : Ptr} {total paid d : Nat} {f : Custody.State}

structure Effect (s v : SvmState) (ctx r l p seq : Ptr) (total paid d : Nat)
    (f : Custody.State) : Prop where
  history : ∃ u, Pending s u ctx r l p total paid d f ∧ Posted u v p r seq
  pool : value v (p+48) = value s (p+48) + d
  dust : value v (p+64) = value s (p+64) + surplus total paid d
  counter : v.readU64 (p+80) = seq
  ledger : Allocation v l f (paid+d)
  price : Paid v ctx (paid+d)
  rowDebt : value v (r+48) = d
  rowDust : value v (r+64) = surplus total paid d
  level : v.stackSp = s.stackSp
  quiet : traceOf v = traceOf s

theorem effect (room : Layout ctx r l p)
    (h : Pending s u ctx r l p total paid d f) (posted : Posted u v p r seq) :
    Effect s v ctx r l p seq total paid d f := by
  obtain ⟨a1,a2,a3,a4⟩ := room
  have word (i j : Ptr) (le : i.toNat+j.toNat+8 ≤ p.toNat) :
      v.readU64 (i+j) = u.readU64 (i+j) := by
    have e : (i+j).toNat = i.toNat+j.toNat := u64_add_toNat_noWrap (by omega)
    exact MemBytes.readU64_of_mem_eq (by omega) (fun k _ lt => posted.keep k (by omega))
  have wide (i j : Ptr) (le : i.toNat+j.toNat+16 ≤ p.toNat) :
      value v (i+j) = value u (i+j) := by
    have e : (i+j).toNat = i.toNat+j.toNat := u64_add_toNat_noWrap (by omega)
    exact WideMemory.unchanged (by unfold Fits;omega) (fun k _ lt => posted.keep k (by omega))
  refine ⟨⟨u,h,posted⟩,posted.principal.trans h.base,posted.dust.trans h.rounding,posted.revision,
    ⟨?_,?_,?_⟩,⟨?_,?_⟩,?_,?_,posted.level.trans h.level,posted.quiet.trans h.quiet⟩
  · rw [word l 44 (by change l.toNat+44+8 ≤ _;omega),h.account.active]
  · exact (word l 52 (by change l.toNat+52+8 ≤ _;omega)).trans h.account.fees
  · rw [word l 60 (by change l.toNat+60+8 ≤ _;omega),h.account.settlement]
  · exact (wide ctx 128 (by change ctx.toNat+128+16 ≤ _;omega)).trans h.price.ticks
  · rw [word ctx 144 (by change ctx.toNat+144+8 ≤ _;omega),h.price.charged]
  · exact (wide r 48 (by change r.toNat+48+16 ≤ _;omega)).trans h.debt
  · exact (wide r 64 (by change r.toNat+64+16 ≤ _;omega)).trans h.dust

theorem route (lookup : Collect.shard ctx slot t = .ok p s) :
    Collect.credit ctx slot r l t = payment ctx r l p (Collect.collectionEvent ctx slot p r) s := by
  rw [CollectPayment.split]
  simp only [Bind.bind,SolanaM.bind,lookup]

theorem ready (lookup : Collect.shard ctx slot t = .ok p s)
    (room : Layout ctx r l p) (h : Inputs s ctx r l total paid d f)
    (yes : FitsCredit s p d (surplus total paid d) seq) :
    ∃ v, Collect.credit ctx slot r l t = Collect.collectionEvent ctx slot p r (atoms paid d) v ∧
      Effect s v ctx r l p seq total paid d f := by
  obtain ⟨a,b,c,e⟩ := room
  obtain ⟨y,z,first,second,costs,moved,alloc⟩ := price ⟨a,b,c,e⟩ h
  have pending := state ⟨a,b,c,e⟩ costs moved alloc (p := p)
  obtain ⟨v,run,posted⟩ := accepted ⟨by omega,e⟩ ((agrees pending).mpr yes)
  exact ⟨v,(route lookup).trans (forward first second run _),effect ⟨a,b,c,e⟩ pending posted⟩

theorem refused (lookup : Collect.shard ctx slot t = .ok p s)
    (room : Layout ctx r l p) (h : Inputs s ctx r l total paid d f)
    (no : ¬ ∃ seq, FitsCredit s p d (surplus total paid d) seq) :
    ∃ v, Collect.credit ctx slot r l t = .err 6010 v ∧ traceOf v = traceOf s := by
  obtain ⟨y,z,first,second,costs,moved,alloc⟩ := price room h
  have pending := state room costs moved alloc
  obtain ⟨a,b,c,e⟩ := room
  obtain ⟨v,run,quiet⟩ := CollectPost.refused (r := r) (p := p) (s := z) ⟨by omega,e⟩
    (fun ⟨w,hw⟩ => no ⟨w,(agrees pending).mp hw⟩)
  exact ⟨v,(route lookup).trans (reject first second run _),quiet.trans pending.quiet⟩

end Program.CollectCredit
