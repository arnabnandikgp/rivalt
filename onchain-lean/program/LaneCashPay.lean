import LaneCashReads

namespace Program.LaneCashPay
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
open LaneCashLocate (Services Loaded)
open CollectPoolLocator (Located Sized)
variable {la pa : Ptr} {D : CollectPoolLocator.Layout}
open LaneCashPlan (funds pay AccountsPaid)
open LaneCashWire (money)
open WideMemory (value)
open LaneCashDebt (charge dust)
variable {d f : Nat} {ip : Ptr}

open LaneCashReads (Bill)
open LaneCashBacking (Allocation credit)

theorem zero (b : Bill s ctx 0 f) (e : Env) (a : Accounts) (xs : List Raw) (ip : Ptr) :
    pay e a xs 0 = some none ∧ LaneCashPool.post ctx ip s = .ok 0 s :=
  ⟨LaneCashSelection.zero,LaneCashJournal.zero b.due ip⟩

theorem noPair (pos : 0 < d) (bad : load e a xs = none) : pay e a xs d = none := by
  cases eq : pay e a xs d with
  | none => rfl
  | some pair =>
    obtain ⟨_,_,_,ok,_⟩ := (LaneCashSelection.debt pos).mp eq
    rw [bad] at ok
    contradiction

theorem denied (pos : 0 < d) (ok : load e a xs = some (l,pool))
    (bad : ¬LaneCashBacking.space (funds l pool) d (money a).fraction) :
    pay e a xs d = none := by
  cases eq : pay e a xs d with
  | none => rfl
  | some pair =>
    obtain ⟨x,y,z,found,paid,_⟩ := (LaneCashSelection.debt pos).mp eq
    rw [ok] at found
    cases found
    rcases LaneCashBacking.decision.mp paid with ⟨zero,_⟩|⟨_,space,_⟩
    · omega
    · exact False.elim (bad space)

structure Receipt (s t : SvmState) (ctx ip : Ptr) (D : CollectPoolLocator.Layout)
    (xs : List Raw) (used : List Key) (p : AccountsPaid) (seq : Ptr) : Prop where
  revision : seq.toNat = p.allocation.sequence
  positive : 0 < seq.toNat
  history : ∃ u la pa, Loaded s u ctx (ip+53) xs used p.ledger p.pool la pa ∧
    dataPtr la = D.ptr p.ledger.account.key ∧ dataPtr pa = D.ptr p.pool.account.key ∧
    LaneCashPosted.Output u t (dataPtr la) (dataPtr pa) p.allocation

theorem decision (pos : 0 < d) (b : Bill s ctx d (money a).fraction)
    (h : Services s ctx (ip+53) xs used e a lk pk market)
    (atPtr : Located D.ptr (s.readU64 (ctx+152)) xs) (sz : Sized D xs)
    (low : ctx.toNat+472 ≤ 0x400000000) :
    (∃ p t seq, pay e a xs d = some (some p) ∧ LaneCashPool.post ctx ip s = .ok seq t ∧
      Receipt s t ctx ip D xs used p seq) ∨
    (pay e a xs d = none ∧ ∃ code t, LaneCashPool.post ctx ip s = .err code t ∧
      traceOf t = traceOf s) := by
  have more : value s (ctx+208) ≠ 0 := by rw [b.due];omega
  rcases LaneCashLocate.decision h with ⟨l,pool,la,pa,u,ok,out⟩|⟨no,fail⟩
  · have layout := LaneCashPair.layout h atPtr sz low ok out
    have reads := LaneCashReads.inputs h ok out low b
    obtain ⟨ptrL,ptrP⟩ := LaneCashPair.addresses h atPtr ok out
    obtain ⟨_,_,_,first,second⟩ := out.steps
    rcases LaneCashDistribution.decision layout reads more first second with
      ⟨space,t,op,post⟩|⟨bad,t,code,op,quiet,_⟩
    · have count := (LaneCashDistribution.criteria.mp space).2.1.2.2
      have seq : (UInt64.ofNat ((funds l pool).sequence+1)).toNat =
          (funds l pool).sequence+1 := Nat.mod_eq_of_lt count
      let y := LaneCashBacking.apply (funds l pool) d (money a).fraction
      have paid : credit (funds l pool) d (money a).fraction = some y :=
        LaneCashBacking.decision.mpr (Or.inr ⟨pos,space,rfl⟩)
      have yes := (LaneCashSelection.debt (e:=e) (a:=a) (xs:=xs) (pair:=some ⟨l,pool,y⟩) pos).mpr
        ⟨l,pool,y,ok,paid,rfl⟩
      exact Or.inl ⟨_,t,_,yes,op,seq,by rw [seq];omega,u,la,pa,out,ptrL,ptrP,post⟩
    · exact Or.inr ⟨denied pos ok bad,code,t,op,quiet.trans out.effect.trace⟩
  · exact Or.inr ⟨noPair pos no,LaneCashReads.failed fail more⟩

end Program.LaneCashPay
