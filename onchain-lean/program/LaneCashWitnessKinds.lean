import LaneCashAlias

namespace Program.LaneCashWitnessKinds
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts market Request)
open Governance (Env)
open Creation (seed)
open LaneCashPlan (Plan witnesses)
variable {z : SvmState} {a : Accounts} {p l : Ptr} {x y : Raw} {risk : Raw} {seeds : List Bytes}
    {rows : List Raw} {env : Env} {plan : Plan} {req : Request} {k : Key} {ks : List Key}
    {ledger pool : Raw} {row : Portfolio.Row}

def Derived (env : Env) (k : Key) := ∃ seeds bump, env.derive seeds = some (k,bump)

def Kind (x : Raw) :=
  x.data.length = 51 ∨ x.data.length = 243 ∨ x.data.length = 88 ∨ x.data.length = 4393 ∨
  (x.data.length = 76 ∧ x.data.take 8 = LaneEndWire.ledgerTag)

def Found (env : Env) (rows : List Raw) (k : Key) :=
  Derived env k ∧ ∃ x ∈ rows, x.account.key = k ∧ Kind x

theorem marketRows (ok : LaneCashPlan.snapshot env a rows = some (row,ks)) :
    ∀ k ∈ ks, Found env rows k := by
  simp [LaneCashPlan.snapshot,Option.bind_eq_some_iff,Prod.exists] at ok
  obtain ⟨mk,_,st,⟨b1,state⟩,risk,⟨b2,report⟩,_,loaded,rfl,rfl⟩ := ok
  simp [RiskWire.load,guard,Option.bind_eq_some_iff,RiskWire.schema] at loaded
  obtain ⟨y,left,z,right,checks⟩ := loaded
  obtain ⟨hy,eqy⟩ := RiskWire.lookup_bound left
  obtain ⟨hz,eqz⟩ := RiskWire.lookup_bound right
  intro key mem
  simp only [List.mem_cons,List.not_mem_nil,or_false] at mem
  rcases mem with rfl|rfl
  · exact ⟨⟨_,b1,state⟩,y,hy,eqy,Or.inl (by grind only)⟩
  · exact ⟨⟨_,b2,report⟩,z,hz,eqz,Or.inr (Or.inl (by grind only))⟩

theorem pair (ok : LaneCashPlan.load env a rows = some (ledger,pool)) :
    Found env rows ledger.account.key ∧ Found env rows pool.account.key := by
  obtain ⟨h1,h2⟩ := LaneCashRetained.present ok
  obtain ⟨s1,s2⟩ := LaneCashPageJournal.sizes ok
  simp [LaneCashPlan.load,guard,Option.bind_eq_some_iff,Prod.exists,RiskWire.schema] at ok
  obtain ⟨l,⟨b1,d1⟩,x,left,firstChecks,p,⟨b2,d2⟩,y,right,checks⟩ := ok
  have xl := (RiskWire.lookup_bound left).2
  have yp := (RiskWire.lookup_bound right).2
  refine ⟨⟨⟨LaneEndWitness.ledgerSeeds a.domain,b1,?_⟩,ledger,h1,rfl,
      Or.inr (Or.inr (Or.inr (Or.inr ⟨s1,?_⟩)))⟩,
    ⟨⟨[seed "settle",market a,Creation.zeros 2],b2,?_⟩,pool,h2,rfl,Or.inr (Or.inr (Or.inl s2))⟩⟩
  all_goals grind only

theorem paid (ok : LaneCashPlan.plan env a rows req = some plan) :
    ∀ k ∈ witnesses plan, Found env rows k := by
  rcases LaneCashSelection.decision.mp ok with ⟨_,_,_,rfl⟩|⟨_,x,ks,_,pairOpt,snap,_,op,rfl⟩
  · simp [witnesses,LaneCashPlan.topUp]
  have market := marketRows snap
  by_cases zero : (Portfolio.due x).toNat = 0
  · rw [zero,LaneCashSelection.zero] at op
    cases op
    exact market
  obtain ⟨l,p,y,found,_,rfl⟩ := (LaneCashSelection.debt (Nat.pos_of_ne_zero zero)).mp op
  obtain ⟨hl,hp⟩ := pair found
  intro k mem
  change k ∈ l.account.key :: p.account.key :: ks at mem
  simp only [List.mem_cons] at mem
  rcases mem with rfl|rfl|mem
  · exact hl
  · exact hp
  · exact market _ mem

end Program.LaneCashWitnessKinds
