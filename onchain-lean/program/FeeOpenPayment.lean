import FeeOpenSeeds
import FeeOpenPlan

namespace Program.FeeOpenPayment
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open FeeOpenRule (selected header seeds cost proposed distinct fresh)
open FeeOpenSeeds (args prepare pay)
variable {s t : SvmState} {x m y pid ix : Ptr} {a b d sys : Row} {rt : StartRule.Runtime}
    {msg : Bytes} {bump : UInt8} {env : Governance.Env} {z : Ptr} {w : SvmState}

structure Contract (s : SvmState) (x m y z pid ix : Ptr) (env : Governance.Env)
    (rt : StartRule.Runtime) (msg : Bytes) (a b d sys : Row) : Prop where
  stage : ProducerStage.Context s (args s m ix) x y z pid 3 59 (prepare m ix)
    env a.raw d.raw sys.raw d.funds (seeds b.raw msg)
  find : rt.find = env.derive
  program : env.runtime.clearing = rt.env.program
  balance : CreateBank.funds s x = a.funds.toNat
  rate : rt.rate = s.rent.lamportsPerByteYear.toNat
  signed : selected msg
  different : distinct a b d sys
  head : header rt a b

variable (q : Contract s x m y z pid ix env rt msg a b d sys)
include q

theorem price : CreateBank.cost s 59 = cost rt := by
  change 128*s.rent.lamportsPerByteYear.toNat + s.rent.lamportsPerByteYear.toNat*59 = 187*rt.rate
  rw [q.rate];omega

theorem proposedIff :
    ProducerStage.Asked env a.raw d.raw sys.raw d.funds (seeds b.raw msg) bump ↔
      proposed rt msg a b d sys = some bump := by
  rw [FeeOpenPlan.proposedIff,and_iff_right q.signed,and_iff_right q.different,and_iff_right q.head,q.find]
  simp only [ProducerStage.Asked,CreateFresh.Ready,Creation.payer,Bool.and_eq_true,
    beq_iff_eq,q.stage.sign,q.stage.debit,true_and,fresh]
  constructor
  · rintro ⟨⟨⟨key,exe⟩,w,owner,val,emp,off⟩,hit⟩
    exact ⟨⟨val,owner,emp,off,w,key,exe⟩,hit⟩
  · rintro ⟨⟨val,owner,emp,off,w,key,exe⟩,hit⟩
    exact ⟨⟨⟨key,exe⟩,w,owner,val,emp,off⟩,hit⟩

theorem reached (rest : List Row) :
    ProducerStage.Tried s (args s m ix) x y z pid 3 59 d.raw ↔
    FeeOpenRule.called rt msg (a::b::d::sys::rest) = true := by
  rw [ProducerStage.reached q.stage,FeeOpenRule.called,Option.isSome_iff_exists]
  exact exists_congr (fun _ => proposedIff q)

theorem funded : (∃ t, FeeOpen.allocate x m y z pid ix s = .ok bump t) ↔
    proposed rt msg a b d sys = some bump ∧ cost rt ≤ a.funds.toNat := by
  simp only [pay]
  rw [ProducerStage.admissible q.stage,price q,q.balance,proposedIff q]

theorem transferred (ok : FeeOpen.allocate x m y z pid ix s = .ok bump t) :
    CreateBank.Allocated t x y pid 59 a.raw.account.key rt.env.program
      a.funds.toNat (cost rt) := by
  rw [pay] at ok
  rw [← q.program,← q.balance,← price q]
  exact (ProducerStage.allocated q.stage ok).2

end Program.FeeOpenPayment
