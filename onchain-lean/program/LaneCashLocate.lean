import LaneCashKeys

namespace Program.LaneCashLocate
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput CollectTable CollectView
open AccountView (dataPtr keyPtr)
open Governance (Env)
variable {s t u : SvmState} {ctx q acc pid domain : Ptr} {xs : List Raw} {used : List Key}
  {k dom : Key} {x : Raw} {e : Env}
open CollectShardCheck (Valid Links)
open CollectShard (Derived)
variable {slot : Ptr} {market : UInt32}
open LaneCashWire (Accounts)
open LaneCashPlan (load)
open LaneCashSchema (valid)
variable {a : Accounts} {l pool : Raw} {lk pk : Key}

theorem links (v : View s ctx xs used) (h : Links s ctx slot e dom market)
    (fr : Effect s t ctx 96) : Links t ctx slot e dom market := by
  have lo := v.lo
  have hi := v.hi
  have stable := fr.above lo hi
  have id : t.readU64 ctx = s.readU64 ctx :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j _ _ => fr.keep j (by omega) (by omega))
  have a : (ctx+8).toNat = ctx.toNat+8 := u64_add_ofNat_toNat_noWrap (k:=8) (by omega)
  have key : t.readU64 (ctx+8) = s.readU64 (ctx+8) :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j _ _ => fr.keep j (by omega) (by omega))
  have mid : t.readU32 slot = s.readU32 slot := MemBytes.readU32_of_mem_eq h.endSlot
    (fun j ge _ => stable j (Nat.le_trans h.above ge))
  exact ⟨by rw [id];exact CollectProgress.held stable h.id,
    by rw [key];exact CollectProgress.held stable h.dom,mid.trans h.mid,h.above,h.endSlot⟩

theorem swap (v : View t ctx xs (pk::lk::used)) : View t ctx xs (lk::pk::used) := by
  have same (k : Key) : k ∈ lk::pk::used ↔ k ∈ pk::lk::used := by
    simp only [List.mem_cons]
    exact or_left_comm
  refine ⟨v.lo,v.hi,v.tab,v.size,v.cap,v.distinct,?_,fun k h => v.known k ((same k).mp h)⟩
  intro j
  simp only [v.tracked j,same]

structure Services (s : SvmState) (ctx slot : Ptr) (xs : List Raw) (used : List Key)
    (e : Env) (a : Accounts) (lk pk : Key) (market : UInt32) : Prop where
  view : View s ctx xs used
  links : Links s ctx slot e a.domain.account.key market
  room : 200 ≤ s.stackSp.toNat
  keys : LaneCashKeys.Keys e a lk pk market
  ledger : LaneCashDerive.address s ctx = some lk
  shard : ∀ t, Effect s t ctx 96 → Derived t ctx slot pk

structure Loaded (s u : SvmState) (ctx slot : Ptr) (xs : List Raw) (used : List Key)
    (l pool : Raw) (la pa : Ptr) : Prop where
  steps : ∃ t, View t ctx xs (l.account.key::used) ∧ Effect s t ctx 96 ∧
    LaneCashPool.ledger ctx s = .ok (dataPtr la) t ∧
    Collect.shard ctx slot t = .ok (dataPtr pa) u
  ledger : Image (input u) la l
  shard : Image (input u) pa pool
  view : View u ctx xs (l.account.key::pool.account.key::used)
  effect : Effect s u ctx 200

def Failed (s : SvmState) (ctx slot : Ptr) :=
  (∃ code t, LaneCashPool.ledger ctx s = .err code t ∧ traceOf t = traceOf s) ∨
  ∃ code la t u, LaneCashPool.ledger ctx s = .ok la t ∧ Collect.shard ctx slot t = .err code u ∧
    traceOf u = traceOf s

theorem decision (h : Services s ctx slot xs used e a lk pk market) :
    (∃ l pool la pa u, load e a xs = some (l,pool) ∧ Loaded s u ctx slot xs used l pool la pa) ∨
    (load e a xs = none ∧ Failed s ctx slot) := by
  have room := h.room
  have v := h.view
  have no (bad : ∀ l pool, ¬LaneCashKeys.selected e a xs lk pk market l pool) :
      load e a xs = none := by
    cases step : load e a xs with
    | none => rfl
    | some y =>
      obtain ⟨l,pool⟩ := y
      exact False.elim (bad l pool ((LaneCashKeys.rule h.keys).mp step))
  rcases LaneCashWitness.decision v ⟨h.links.id,h.links.dom⟩ (by omega) h.ledger with
    ⟨_,l,la,t,left,validL,ledger,next,fr,first⟩|⟨bad,err⟩
  · have depth := fr.level
    rcases LaneCashShard.decision next (links v h.links fr) (by omega) (h.shard t fr) with
      ⟨pool,pa,u,right,validP,shard,last,post,second⟩|⟨bad,code,u,err,quiet⟩
    · have ok := (LaneCashKeys.rule h.keys).mpr ⟨left,validL,right,validP⟩
      refine Or.inl ⟨l,pool,la,pa,u,ok,⟨t,by rw [(RiskWire.lookup_bound left).2];exact next,fr,first,second⟩,moved (post.above next.lo next.hi) ledger,
        shard,?_,chain fr post⟩
      rw [(RiskWire.lookup_bound left).2,(RiskWire.lookup_bound right).2]
      exact swap last
    · exact Or.inr ⟨no (fun _ pool x => bad ⟨pool,x.2.2⟩),
        Or.inr ⟨code,_,t,u,first,err,quiet.trans fr.trace⟩⟩
  · exact Or.inr ⟨no (fun l _ x => bad ⟨l,x.1,x.2.1⟩),Or.inl err⟩

end Program.LaneCashLocate
