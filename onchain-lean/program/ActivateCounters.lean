import ActivateCounter

namespace Program.ActivateCounters
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage ActivateShards GovernInput GovernCheck

def check (mp p q r l pid : Ptr) : SolanaM Unit := do
  let mask := (← Activate.counter mp p pid) ||| (← Activate.counter mp q pid) |||
    (← Activate.counter mp r pid) ||| (← Activate.counter mp l pid)
  SolanaM.require (mask == 15) 6013

structure Linked (s : SvmState) (mp p q r l pid : Ptr) (e : Env) (m a b c d : Raw) : Prop where
  distinct : [a.account.key,b.account.key,c.account.key,d.account.key].Nodup
  one : ActivateCounterKey.Linked s mp p pid m a e
  two : ∀ i t, Activate.counter mp p pid s = .ok i t →
    ActivateCounterKey.Linked t mp q pid m b e
  three : ∀ i j t u, Activate.counter mp p pid s = .ok i t → Activate.counter mp q pid t = .ok j u →
    ActivateCounterKey.Linked u mp r pid m c e
  four : ∀ i j k t u v, Activate.counter mp p pid s = .ok i t → Activate.counter mp q pid t = .ok j u →
    Activate.counter mp r pid u = .ok k v → ActivateCounterKey.Linked v mp l pid m d e

variable {s post : SvmState} {mp p q r l pid : Ptr} {e : Env} {m a b c d : Raw}

theorem committed (h : Linked s mp p q r l pid e m a b c d)
    (step : check mp p q r l pid s = .ok () post) :
    Activation.counters e m [a,b,c,d] ∧ Frame s post 416 := by
  simp only [check,bind_ok_iff,require_ok_iff,beq_iff_eq] at step
  obtain ⟨i,t,x,j,u,y,k,v,z,n,w,last,mask,eq⟩ := step
  obtain ⟨ha,ia,fa⟩ := ActivateCounter.committed h.one x
  obtain ⟨hb,jb,fb⟩ := ActivateCounter.committed (h.two i t x) y
  obtain ⟨hc,kc,fc⟩ := ActivateCounter.committed (h.three i j t u x y) z
  obtain ⟨hd,nd,fd⟩ := ActivateCounter.committed (h.four i j k t u v x y z) last
  rw [ia,jb,kc,nd] at mask
  subst w
  exact ⟨(ActivateShards.set _ _ _ _ _ _ h.distinct).mpr ⟨ha,hb,hc,hd,mask⟩,
    compose (compose (compose fa fb) fc) fd⟩

theorem checked (h : Linked s mp p q r l pid e m a b c d) :
    Spec s (check mp p q r l pid s) 416 (Activation.counters e m [a,b,c,d]) := by
  refine ⟨⟨?_,?_⟩,fun _ ok => (committed h ok).2⟩
  · rintro ⟨_,ok⟩;exact (committed h ok).1
  · intro adm
    obtain ⟨ha,hb,hc,hd,mask⟩ := (ActivateShards.set _ _ _ _ _ _ h.distinct).mp adm
    obtain ⟨t,x⟩ := ActivateCounter.complete h.one ha
    obtain ⟨u,y⟩ := ActivateCounter.complete (h.two _ t x) hb
    obtain ⟨v,z⟩ := ActivateCounter.complete (h.three _ _ t u x y) hc
    obtain ⟨w,last⟩ := ActivateCounter.complete (h.four _ _ _ t u v x y z) hd
    refine ⟨w,?_⟩
    simp only [check,bind_ok_iff,require_ok_iff,beq_iff_eq]
    exact ⟨_,_,x,_,_,y,_,_,z,_,_,last,mask,rfl⟩

end Program.ActivateCounters
