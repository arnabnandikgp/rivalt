import CollectPayEnd

namespace Program.CollectPayPaid
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Portfolio
open CollectDistribution CollectCharge CollectSerialized CollectProgress CollectPair CollectMask CollectView CollectBits CollectWitness
open CollectPrefix CollectRows CollectBudgetPass CollectBefore CollectPayEnd

def pay (s : SvmState) (b : Book) (l : Ptr) (a : Int) :=
  CollectCross.pay b.ctx b.p l (UInt64.ofNat (positions b)) (UInt64.ofNat a.toNat) s

def Approved (b : Book) (rows : List Row) (payments : List Collection) (out : Cross.Stage) :=
  hostRun b rows payments = some out ∧ Cross.accountSet b.xs out.used = true

variable {b : Book} {base s t : SvmState} {rows : List Row} {amount l : Ptr}
    {f : Custody.State} {a : Int} {payments : List Collection} {out : Cross.Stage}

theorem split (h : Plan b base s l amount rows a payments f) :
    pay s b l a = .ok () t ↔
      ∃ u v, program s b l rows = .ok () u ∧ Collect.finish b.ctx u = .ok () v ∧
        t = v.writeU64 (b.p+83) (UInt64.ofNat a.toNat) := by
  have cap := h.init.cap
  have n : (UInt64.ofNat (positions b)).toNat = rows.length := by
    rw [h.ok.1.size,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
  have len := h.ok.1.size
  rw [pay,CollectPayLoop.pay _ _ _ _ _ (by omega),n]
  simp only [program,CollectSweep.applyAll,bind_ok_iff,OwnerContext.one,slot,
    Nat.mul_zero,Nat.add_zero,storeU64,rawStoreU64,SvmStep.ok.injEq,true_and]
  grind

theorem decision (h : Plan b base s l amount rows a payments f) :
    (∃ t, pay s b l a = .ok () t) ↔ ∃ out, Approved b rows payments out := by
  constructor
  · rintro ⟨t,run⟩
    obtain ⟨u,v,first,last,_⟩ := (split h).mp run
    obtain ⟨out,ok⟩ := (sweep h).mp ⟨_,first⟩
    exact ⟨out,ok,((finished h first ok v).mp last).1⟩
  · rintro ⟨out,ok,accepted⟩
    obtain ⟨u,first⟩ := (sweep h).mpr ⟨_,ok⟩
    have last := (finished h first ok u).mpr ⟨accepted,rfl⟩
    exact ⟨_,(split h).mpr ⟨_,_,first,last,rfl⟩⟩

theorem receipt (h : Plan b base s l amount rows a payments f)
    (op : pay s b l a = .ok () t) (ok : hostRun b rows payments = some out) :
    Cross.accountSet b.xs out.used = true ∧
    BytesAt t b.p (write64 out.margin.data 83 (UInt64.ofNat a.toNat)) ∧
    traceOf t = traceOf (OwnerTriple.logged s out.logs) ∧
    t.stackSp.toNat+368*out.logs.length = s.stackSp.toNat := by
  obtain ⟨u,v,first,last,rfl⟩ := (split h).mp op
  obtain ⟨yes,rfl⟩ := (finished h first ok v).mp last
  obtain ⟨prog,im,len⟩ := effects h first ok
  have write := StoreImage.word im 83 (UInt64.ofNat a.toNat) (by omega)
  obtain ⟨⟨es,logs,trace⟩,depth⟩ := prog
  change out.logs = [] ++ es at logs
  rw [List.nil_append] at logs
  change v.stackSp.toNat+368*out.logs.length = s.stackSp.toNat+368*0 at depth
  rw [Nat.mul_zero,Nat.add_zero] at depth
  exact ⟨yes,write.data,write.quiet.trans (by rw [logs];exact trace),depth⟩

end Program.CollectPayPaid
