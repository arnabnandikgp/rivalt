import CollectArrange

namespace Program.CollectSequence
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage
open CollectSearch CollectLookup CollectMask OwnerEvents GovernInput
open CollectTable
open CollectView
open CollectVisit CollectSelected Governance
open CollectPath

/-! Operational decomposition with the actual runtime states. -/
variable {s t u v y : SvmState} {ctx p b d pid st a r : Ptr} {f : Found}
    {xs : List Raw} {used : List Key} {keys : RiskWire.Keys}

theorem bind {α β : Type} {op : SolanaM α} {x : α} (h : op s = .ok x t)
    (k : α → SolanaM β) : (op >>= k) s = k x t := by
  simp only [Bind.bind,SolanaM.bind,h]

theorem stages (first : start p (s.readU64 ctx) s = .ok b t)
    (second : Collect.lookup ctx b 2 t = .ok st u) :
    locate ctx p s = finish ctx p (s.readU64 ctx) (s.readU64 (ctx+8)) b st u := by
  rw [CollectPath.split,CollectPath.run,bind first,bind second]

theorem last (valid : state st pid b u = .ok () u)
    (hit : Collect.lookup ctx b 3 (CollectArrange.args u p d b) = .ok a y) :
    finish ctx p pid d b st u = .ok (result pid d b st a) y := by
  rw [finish,bind valid,bind (CollectArrange.run u p d b),bind hit]
  rfl

theorem necessary (h : finish ctx p pid d b st u = .ok f y) :
    ∃ t, state st pid b u = .ok () t := by
  rw [finish,bind_ok_iff] at h
  obtain ⟨_,t,one,_⟩ := h
  exact ⟨t,one⟩

theorem refused {α β : Type} {op : SolanaM α} {code : Ptr} (h : op s = .err code t)
    (k : α → SolanaM β) : (op >>= k) s = .err code t := by
  simp only [Bind.bind,SolanaM.bind,h]

structure Addresses (s : SvmState) (ctx p : Ptr) (keys : RiskWire.Keys) : Prop where
  market : Address.result (CollectMarket.search s p (s.readU64 ctx)) (CollectMarket.buffer s+64)
    = some keys.market
  stateKey : ∀ t, start p (s.readU64 ctx) s = .ok (CollectMarket.buffer s) t →
    Agrees t ctx (CollectMarket.buffer s) 2 keys.state
  riskKey : ∀ t st u, start p (s.readU64 ctx) s = .ok (CollectMarket.buffer s) t →
    Collect.lookup ctx (CollectMarket.buffer s) 2 t = .ok st u →
    Agrees (CollectArrange.args u p (s.readU64 (ctx+8)) (CollectMarket.buffer s))
      ctx (CollectMarket.buffer s) 3 keys.risk

theorem stateMissing (view : View s ctx xs used) (addr : Addresses s ctx p keys)
    (room : 152 ≤ s.stackSp.toNat) (absent : RiskWire.lookup xs keys.state = none) :
    ∃ t, locate ctx p s = .err 6027 t ∧ Frame s t 152 := by
  obtain ⟨w,start,fr,_⟩ := CollectMarket.returned (by omega) addr.market
  have lo := fr.level
  obtain ⟨t,miss,frame⟩ := missing (CollectView.advance view fr) (by omega) (addr.stateKey w start) absent
  refine ⟨t,?_,compose fr frame⟩
  rw [CollectPath.split,CollectPath.run,bind start,refused miss]

end Program.CollectSequence
