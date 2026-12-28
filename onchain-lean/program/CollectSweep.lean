import CollectPair

namespace Program.CollectSweep
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Portfolio
open CollectDistribution CollectCharge CollectSerialized CollectProgress CollectPair

/-! A conditional loop proof. Require only the input contract at
each reachable prefix. A rejected position has no suffix obligation. -/
def applyAll (s : SvmState) (ctx a r l : Ptr) (i n : Nat) :=
  CollectPayGroup.run ctx (slot a i) r l n s

def Ready (ctx a l : Ptr) (e : Env) (dir : RiskWire.Directory) (c : Context)
    (f : Custody.State) (total : Nat) (s : SvmState) (st : Cross.Stage)
    (r : Ptr) (i prior : Nat) : List Row → Prop
  | [] => True
  | x :: xs => ∃ keys, dir c.domainId x.market = some keys ∧
    CollectPair.Inputs s ctx a r l e c st keys i x total prior f ∧
    ∀ t out, CollectPair.source s ctx a r l i = .ok () t → host e c st keys x total prior = some out →
      Ready ctx a l e dir c f total t (CollectSeries.project out i (paymentAt total prior x))
        (r+80) (i+1) (prior+(due x).toNat) xs

variable {s t : SvmState} {ctx a r l : Ptr} {e : Env} {dir : RiskWire.Directory} {c : Context}
    {st out : Cross.Stage} {keys : RiskWire.Keys} {i total prior n : Nat}
    {x : Row} {xs : List Row} {f : Custody.State}

theorem next :
    applyAll s ctx a r l i (n+1) = .ok () t ↔
      ∃ u, CollectPair.source s ctx a r l i = .ok () u ∧ applyAll u ctx a (r+80) l (i+1) n = .ok () t := by
  have step : slot a (i+1) = slot a i + 96 := by
    rw [slot,slot,Nat.mul_succ,← Nat.add_assoc,UInt64.ofNat_add,UInt64.add_assoc];rfl
  simp only [applyAll,CollectPayGroup.run,bind_ok_iff,step,CollectPair.source,OwnerContext.one]

theorem success (h : Ready ctx a l e dir c f total s st r i prior xs) :
    (∃ t, applyAll s ctx a r l i xs.length = .ok () t) ↔
      ∃ out, CollectSeries.run e dir c st i total prior xs = some out := by
  induction xs generalizing s st r i prior with
  | nil => exact iff_of_true ⟨s,rfl⟩ ⟨st,rfl⟩
  | cons x xs ih =>
    obtain ⟨keys,lookup,input,more⟩ := h
    simp only [List.length_cons,next,CollectSeries.next lookup,Option.bind_eq_some_iff]
    constructor
    · rintro ⟨t,u,first,last⟩
      obtain ⟨mid,credit⟩ := (CollectPair.agrees input).mp ⟨u,first⟩
      obtain ⟨out,rest⟩ := (ih (more _ _ first credit)).mp ⟨t,last⟩
      exact ⟨out,mid,credit,rest⟩
    · rintro ⟨out,mid,credit,rest⟩
      obtain ⟨u,first⟩ := (CollectPair.agrees input).mpr ⟨mid,credit⟩
      obtain ⟨t,last⟩ := (ih (more _ _ first credit)).mpr ⟨out,rest⟩
      exact ⟨t,u,first,last⟩

theorem projected (h : Progress s t st out) (i : Nat) (y : Collection) :
    Progress s t st (CollectSeries.project out i y) := ⟨h.emitted,h.depth⟩

theorem unchanged (ok : host e c st keys x total prior = some out) :
    out.margin = st.margin := by
  unfold host at ok
  have nonneg : 0 ≤ due x := Int.le_max_left _ _
  by_cases zero : due x = 0
  · rw [CollectShardHost.free (CollectDistribution.empty total prior x zero).1] at ok
    cases ok
    rfl
  have pos : 0 < (paymentAt total prior x).pool := by change 0 < due x;omega
  obtain ⟨_,_,_,_,_,eq⟩ := (CollectShardHost.paid pos _).mp ok
  rw [← eq];rfl

theorem receipt (h : Ready ctx a l e dir c f total s st r i prior xs)
    (image : BytesAt s a st.margin.data)
    (op : applyAll s ctx a r l i xs.length = .ok () t)
    (ok : CollectSeries.run e dir c st i total prior xs = some out) :
    Progress s t st out ∧ BytesAt t a out.margin.data := by
  induction xs generalizing s st r i prior with
  | nil =>
    rw [CollectSeries.empty] at ok
    change SvmStep.ok () s = _ at op
    cases ok
    cases op
    exact ⟨⟨⟨[],by simp,by rw [OwnerTriple.noneLogged]⟩,rfl⟩,image⟩
  | cons x xs ih =>
    obtain ⟨keys,lookup,input,more⟩ := h
    rw [List.length_cons,next] at op
    rw [CollectSeries.next lookup,Option.bind_eq_some_iff] at ok
    obtain ⟨u,first,last⟩ := op
    obtain ⟨mid,credit,rest⟩ := ok
    obtain ⟨one,margin⟩ := CollectPair.receipt input first credit
    rw [← unchanged (e := e) (c := c) (st := st) (keys := keys) (x := x)
      (total := total) (prior := prior) credit] at margin
    obtain ⟨two,final⟩ := ih (more _ _ first credit) margin last rest
    exact ⟨CollectPair.chain (projected one _ _) two,final⟩

end Program.CollectSweep
