import JournalOpenSeeds
import PrefundBank

namespace Program.JournalOpenFresh
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open OwnerPair (program)
variable {s t u v w : SvmState} {p len pid ix tag size : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {env : Governance.Env} {msg : Bytes} {bump : UInt8} {rows rest out : List Row}
open JournalOpenRule
variable {f : Fixed}
open JournalOpenHeader (Slots slots Images)
variable {q : Slots}
open JournalOpenSeeds (args prepare allocate pay)

/-- Shared bank facts. The fresh System service is used only when the
destination has no balance. Do not apply it to a prefunded journal. -/
structure Base (s : SvmState) (q : Slots) (env : Governance.Env)
    (rt : Runtime) (msg : Bytes) (f : Fixed) : Prop where
  stage : f.journal.funds = 0 → ProducerStage.Context s (args s q) q.g q.y q.z q.pid 4 204
    (prepare q) env f.gov.raw f.journal.raw f.sys.raw f.journal.funds (seeds f)
  find : rt.find = env.derive
  program : env.runtime.clearing = rt.env.program
  balance : CreateBank.funds s q.g = f.gov.funds.toNat
  rate : rt.rate = s.rent.lamportsPerByteYear.toNat
  signed : selected msg
  different : distinct f = true
  head : header rt f
  images : Images s q rt f

abbrev Allocated (t : SvmState) (q : Slots) (f : Fixed) (rt : Runtime) :=
  PrefundBank.Allocated t q.g q.y q.pid 204 f.gov.raw.account.key rt.env.program
    f.gov.funds.toNat (charge rt f) f.journal.funds.toNat

variable (h : Base s q env rt msg f)
include h

theorem price : CreateBank.cost s 204 = cost rt := by
  change 128*s.rent.lamportsPerByteYear.toNat + s.rent.lamportsPerByteYear.toNat*204 = 332*rt.rate
  rw [h.rate];omega

variable (zero : f.journal.funds = 0)
include zero

theorem proposedIff :
    ProducerStage.Asked env f.gov.raw f.journal.raw f.sys.raw f.journal.funds (seeds f) bump ↔
      proposed rt msg f = some bump := by
  rw [JournalOpenPlan.proposedIff,and_iff_right h.signed,and_iff_right h.different,
    and_iff_right h.head,h.find]
  have sys := h.head.2.2.2.2.2.2
  simp only [ProducerStage.Asked,CreateFresh.Ready,Creation.payer,Bool.and_eq_true,
    beq_iff_eq,h.head.1,h.head.2.1,sys.1,sys.2,zero,true_and,vacant]

theorem reached (rest : List Row) :
    ProducerStage.Tried s (args s q) q.g q.y q.z q.pid 4 204 f.journal.raw ↔
    called rt msg (f.list rest) = true := by
  change _ ↔ (asked rt msg f).isSome = true
  rw [ProducerStage.reached (h.stage zero),Option.isSome_iff_exists]
  apply exists_congr
  intro n
  rw [proposedIff h zero,JournalOpenPlan.proposedIff,JournalOpenPlan.askedIff,reachable]
  simp [zero]

theorem funded : (∃ t, allocate q s = .ok bump t) ↔
    proposed rt msg f = some bump ∧ charge rt f ≤ f.gov.funds.toNat := by
  simp only [JournalOpenSeeds.branch h.images,ite_eq_left zero,pay]
  rw [ProducerStage.admissible (h.stage zero),price h,h.balance,proposedIff h zero]
  simp [charge,zero]

theorem transferred (ok : allocate q s = .ok bump t) : Allocated t q f rt := by
  rw [JournalOpenSeeds.branch h.images,ite_eq_left zero,pay] at ok
  unfold Allocated PrefundBank.Allocated charge
  rw [zero,UInt64.toNat_zero,Nat.add_zero,Nat.sub_zero,Nat.add_zero,
    ←h.program,←h.balance,←price h]
  exact (ProducerStage.allocated (h.stage zero) ok).2

end Program.JournalOpenFresh
