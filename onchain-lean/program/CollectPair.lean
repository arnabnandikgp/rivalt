import CollectSeries

namespace Program.CollectPair
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Portfolio
open CollectDistribution CollectCharge CollectSerialized CollectProgress

/-! Give the free and charged branches a common statement about
commit decisions, the new margin and accumulated receipts. -/
structure Free (s : SvmState) (a r : Ptr) (st : Cross.Stage) (i : Nat) (x : Row) : Prop where
  empty : due x = 0
  prepared : SlotData s r x
  margin : BytesAt s a st.margin.data
  room : 154+96*i+76 ≤ st.margin.data.length
  sep : r.toNat+48 ≤ a.toNat

def Inputs (s : SvmState) (ctx a r l : Ptr) (e : Env) (c : Context) (st : Cross.Stage)
    (keys : RiskWire.Keys) (i : Nat) (x : Row) (total prior : Nat) (f : Custody.State) :=
  Free s a r st i x ∨ ∃ used, CollectRowReceipt.Inputs s ctx a r l e c.domain.key c.margin.key
    st keys used i x total prior f

def source (s : SvmState) (ctx a r l : Ptr) (i : Nat) :=
  Collect.applyRow ctx (slot a i) r l s

def host (e : Env) (c : Context) (st : Cross.Stage) (keys : RiskWire.Keys) (x : Row)
    (total prior : Nat) :=
  Cross.credit e.runtime c.domain.key c.margin.key st keys x (paymentAt total prior x)

structure Progress (s t : SvmState) (st out : Cross.Stage) : Prop where
  emitted : ∃ es, out.logs = st.logs ++ es ∧ traceOf t = traceOf (OwnerTriple.logged s es)
  depth : t.stackSp.toNat + 368*out.logs.length = s.stackSp.toNat + 368*st.logs.length

variable {s t : SvmState} {ctx a r l : Ptr} {e : Env} {c : Context} {st out : Cross.Stage}
    {keys : RiskWire.Keys} {i total prior : Nat} {x : Row} {f : Custody.State}

theorem free (h : Free s a r st i x) (ctx l : Ptr) :
    ∃ t, source s ctx a r l i = .ok () t ∧
      StoreImage.Updated s t a (Cross.updateSlot st.margin i (settled x)).data ∧
      t.stackSp = s.stackSp :=
  CollectCopy.zero h.prepared h.empty h.margin h.room h.sep ctx l

theorem agrees (h : Inputs s ctx a r l e c st keys i x total prior f) :
    (∃ t, source s ctx a r l i = .ok () t) ↔ ∃ out, host e c st keys x total prior = some out := by
  rcases h with h | ⟨_,h⟩
  · obtain ⟨t,op,_⟩ := free h ctx l
    have empty := (CollectDistribution.empty total prior x h.empty).1
    exact iff_of_true ⟨t,op⟩ ⟨_,CollectShardHost.free empty⟩
  · exact CollectRowReceipt.agrees h

theorem receipt (h : Inputs s ctx a r l e c st keys i x total prior f)
    (step : source s ctx a r l i = .ok () t) (ok : host e c st keys x total prior = some out) :
    Progress s t st out ∧ BytesAt t a (Cross.updateSlot st.margin i (settled x)).data := by
  rcases h with h | ⟨_,h⟩
  · obtain ⟨u,run,write,sp⟩ := free h ctx l
    rw [step] at run
    cases run
    rw [host,CollectShardHost.free (CollectDistribution.empty total prior x h.empty).1] at ok
    cases ok
    exact ⟨⟨⟨[],by simp,by rw [OwnerTriple.noneLogged];exact write.quiet⟩,by rw [sp]⟩,write.data⟩
  obtain ⟨pool,seq,_,_,_,eq,_,margin,_,_,log,depth⟩ := CollectRowFinal.receipt h ok step
  have len : out.logs.length = st.logs.length+1 := by
    rw [← eq];simp only [CollectShardHost.stage,List.length_append,List.length_cons,List.length_nil]
  exact ⟨⟨⟨_,by rw [← eq];rfl,log⟩,by rw [len,Nat.mul_succ,Nat.add_comm _ 368,← Nat.add_assoc,depth]⟩,margin⟩

theorem chain {u : SvmState} {last : Cross.Stage} (one : Progress s t st out)
    (two : Progress t u out last) : Progress s u st last := by
  obtain ⟨⟨xs,bx,ax⟩,dx⟩ := one
  obtain ⟨⟨ys,byy,ayy⟩,dy⟩ := two
  refine ⟨⟨xs++ys,by rw [byy,bx,List.append_assoc],?_⟩,by omega⟩
  simp only [OwnerTriple.logged,traceOf,Prod.mk.injEq,List.map_append] at *
  grind

end Program.CollectPair
