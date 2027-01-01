import BudgetOpenSeeds
import PrefundStage

namespace Program.BudgetOpenCall
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open OwnerPair (program)
variable {s t u v w : SvmState} {p len pid ix tag size : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {env : Governance.Env} {msg : Bytes} {bump : UInt8} {rows rest out : List Row}

open BudgetOpenRule
variable {f : Fixed}

open BudgetOpenHeader (Slots Images)
variable {q : Slots}

open BudgetOpenSeeds (args prepare allocate)
open BankSetupMap (Call)

/-- Each syscall contract is required only on its own balance branch. -/
structure Contract (s : SvmState) (q : Slots) (env : Governance.Env)
    (rt : Runtime) (msg : Bytes) (f : Fixed) : Prop where
  empty : f.budget.funds = 0 → ProducerStage.Context s (args s q) q.g q.y q.z q.pid 3 76
    (prepare q) env f.gov.raw f.budget.raw f.sys.raw f.budget.funds (seeds f)
  paid : f.budget.funds ≠ 0 → PrefundStage.Context s (args s q) q.g q.y q.z q.pid 3 76
    (prepare q) env f.gov.raw f.budget.raw f.sys.raw f.budget.funds (seeds f)
  images : Images s q rt f
  find : rt.find = env.derive
  program : env.runtime.clearing = rt.env.program
  balance : CreateBank.funds s q.g = f.gov.funds.toNat
  rate : rt.rate = s.rent.lamportsPerByteYear.toNat
  signed : selected msg
  different : distinct f = true
  head : header rt f

def Tried (s : SvmState) (q : Slots) (f : Fixed) :=
  if f.budget.funds = 0 then
    ProducerStage.Tried s (args s q) q.g q.y q.z q.pid 3 76 f.budget.raw
  else
    PrefundStage.Tried s (args s q) q.g q.y q.z q.pid 3 76 f.budget.funds f.budget.raw

abbrev Allocated (t : SvmState) (q : Slots) (f : Fixed) (rt : Runtime) :=
  CreateBank.Allocated t q.g q.y q.pid 76 f.gov.raw.account.key rt.env.program
    (f.gov.funds.toNat + f.budget.funds.toNat) (charge rt f + f.budget.funds.toNat)

variable (h : Contract s q env rt msg f)
include h

theorem price : CreateBank.cost s 76 = cost rt := by
  change 128*s.rent.lamportsPerByteYear.toNat + s.rent.lamportsPerByteYear.toNat*76 = 204*rt.rate
  rw [h.rate];omega

theorem emptyIff (zero : f.budget.funds = 0) :
    ProducerStage.Asked env f.gov.raw f.budget.raw f.sys.raw f.budget.funds (seeds f) bump ↔
      proposed rt msg f = some bump := by
  rw [BudgetOpenPlan.proposedIff,and_iff_right h.signed,and_iff_right h.different,
    and_iff_right h.head,h.find]
  obtain ⟨sg,wr,_,_,sys,exe⟩ := h.head
  simp only [ProducerStage.Asked,CreateFresh.Ready,Creation.payer,Bool.and_eq_true,
    beq_iff_eq,sg,wr,sys,exe,candidate,vacant,zero,true_and,and_true,true_implies,and_assoc]

theorem paidIff (positive : f.budget.funds ≠ 0) :
    PrefundStage.Asked env f.budget.raw (seeds f) bump ↔ proposed rt msg f = some bump := by
  rw [BudgetOpenPlan.proposedIff,and_iff_right h.signed,and_iff_right h.different,
    and_iff_right h.head,h.find]
  simp [PrefundStage.Asked,candidate,positive]

theorem reached (rest : List Row) :
    Tried s q f ↔ called rt msg (f.list rest) = true := by
  change _ ↔ (proposed rt msg f).isSome = true
  rw [Option.isSome_iff_exists,Tried]
  split
  next z =>
    rw [ProducerStage.reached (h.empty z)]
    exact exists_congr (fun _ => emptyIff h z)
  next nz =>
    rw [PrefundStage.reached (h.paid nz)]
    exact exists_congr (fun _ => paidIff h nz)

theorem funded : (∃ t, allocate q s = .ok bump t) ↔
    proposed rt msg f = some bump ∧ charge rt f ≤ f.gov.funds.toNat ∧ vacant f.budget := by
  simp only [BudgetOpenSeeds.split h.images]
  by_cases zero : f.budget.funds = 0
  · simp only [ite_eq_left zero]
    rw [ProducerStage.admissible (h.empty zero),price h,h.balance,emptyIff h zero]
    have costEq : charge rt f = cost rt := by simp [charge,zero]
    rw [costEq]
    constructor
    · rintro ⟨ok,cover⟩
      exact ⟨ok,cover,(BudgetOpenPlan.proposedIff.mp ok).2.2.2.1.2 zero⟩
    · rintro ⟨ok,cover,_⟩;exact ⟨ok,cover⟩
  · simp only [ite_eq_right zero]
    change (∃ t, PrefundStage.pay q.g q.y q.z q.pid 3 76 f.budget.funds (prepare q) s =
      .ok bump t) ↔ _
    rw [PrefundStage.admissible (h.paid zero),paidIff h zero,price h,h.balance]
    exact and_congr_right fun _ => and_comm

theorem transferred (ok : allocate q s = .ok bump t) : Allocated t q f rt := by
  rw [BudgetOpenSeeds.split h.images] at ok
  unfold Allocated charge
  rw [← h.program,← h.balance,← price h]
  split at ok
  next z =>
    have alloc := (ProducerStage.allocated (h.empty z) ok).2
    rw [z,UInt64.toNat_zero,Nat.add_zero,Nat.sub_zero,Nat.add_zero]
    exact alloc
  next nz =>
    change PrefundStage.pay q.g q.y q.z q.pid 3 76 f.budget.funds (prepare q) s = _ at ok
    exact (PrefundStage.allocated (h.paid nz) ok).2.1

theorem paidFrame (positive : f.budget.funds ≠ 0)
    (ok : allocate q s = .ok bump t) : Call s t q.g q.y 76 := by
  rw [BudgetOpenSeeds.split h.images,ite_eq_right positive] at ok
  change PrefundStage.pay q.g q.y q.z q.pid 3 76 f.budget.funds (prepare q) s = _ at ok
  exact (PrefundStage.allocated (h.paid positive) ok).2.2

end Program.BudgetOpenCall
