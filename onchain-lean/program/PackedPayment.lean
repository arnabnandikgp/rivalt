import PackedSeeds

namespace Program.PackedPayment
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open PackedRule (pageSeeds)
open PackedPlan (selected number cost header distinct proposed)
open StartRule (fresh)
open PackedSeeds (args prepare pay)
variable {s t w : SvmState} {x m pos y z pid ix : Ptr} {a b c d sys : Row} {msg : Bytes}
    {bump : UInt8} {env : Governance.Env} {rt : StartRule.Runtime}

theorem eligible :
    proposed rt msg a b c d sys = some bump ↔
    selected msg ∧ distinct a b c d sys ∧ header rt a b c ∧ fresh d sys ∧
      rt.find (pageSeeds b.raw c.raw (number msg)) = some (d.raw.account.key,bump) := by
  simp only [proposed,Bind.bind,Option.bind_eq_some_iff,guard]
  split
  · rename_i ok
    obtain ⟨sel,dist,head,fresh⟩ := ok
    rw [and_iff_right sel,and_iff_right dist,and_iff_right head,and_iff_right fresh]
    simp
  · rename_i no
    constructor
    · simp
    · rintro ⟨sel,dist,head,fr,_⟩
      exact (no ⟨sel,dist,head,fr⟩).elim

structure Contract (s : SvmState) (x m pos y z pid ix : Ptr) (env : Governance.Env)
    (rt : StartRule.Runtime) (msg : Bytes) (a b c d sys : Row) : Prop where
  stage : ProducerStage.Context s (args s m pos ix) x y z pid 4 6349 (prepare m pos ix)
    env a.raw d.raw sys.raw d.funds (pageSeeds b.raw c.raw (number msg))
  find : rt.find = env.derive
  program : env.runtime.clearing = rt.env.program
  balance : CreateBank.funds s x = a.funds.toNat
  rate : rt.rate = s.rent.lamportsPerByteYear.toNat
  signed : selected msg
  different : distinct a b c d sys
  head : header rt a b c

variable (q : Contract s x m pos y z pid ix env rt msg a b c d sys)
include q

theorem price : CreateBank.cost s 6349 = cost rt := by
  change 128*s.rent.lamportsPerByteYear.toNat + s.rent.lamportsPerByteYear.toNat*6349 = 6477*rt.rate
  rw [q.rate];omega

theorem proposedIff :
    ProducerStage.Asked env a.raw d.raw sys.raw d.funds (pageSeeds b.raw c.raw (number msg)) bump ↔
      proposed rt msg a b c d sys = some bump := by
  rw [eligible,and_iff_right q.signed,and_iff_right q.different,and_iff_right q.head,q.find]
  simp only [ProducerStage.Asked,CreateFresh.Ready,Creation.payer,Bool.and_eq_true,
    beq_iff_eq,q.stage.sign,q.stage.debit,true_and,fresh]
  constructor
  · rintro ⟨⟨⟨key,exe⟩,w,owner,val,emp,off⟩,hit⟩
    exact ⟨⟨val,owner,emp,off,w,key,exe⟩,hit⟩
  · rintro ⟨⟨val,owner,emp,off,w,key,exe⟩,hit⟩
    exact ⟨⟨⟨key,exe⟩,w,owner,val,emp,off⟩,hit⟩

theorem reached (rest : List Row) :
    ProducerStage.Tried s (args s m pos ix) x y z pid 4 6349 d.raw ↔
    PackedPlan.called rt msg (a::b::c::d::sys::rest) = true := by
  rw [ProducerStage.reached q.stage,PackedPlan.called,Option.isSome_iff_exists]
  exact exists_congr (fun _ => proposedIff q)

theorem funded : (∃ t, PackedStart.allocate x m pos y z pid ix s = .ok bump t) ↔
    proposed rt msg a b c d sys = some bump ∧ cost rt ≤ a.funds.toNat := by
  simp only [pay]
  rw [ProducerStage.admissible q.stage,price q,q.balance,proposedIff q]

theorem transferred (ok : PackedStart.allocate x m pos y z pid ix s = .ok bump t) :
    CreateBank.Allocated t x y pid 6349 a.raw.account.key rt.env.program
      a.funds.toNat (cost rt) := by
  rw [pay] at ok
  rw [← q.program,← q.balance,← price q]
  exact (ProducerStage.allocated q.stage ok).2

end Program.PackedPayment
