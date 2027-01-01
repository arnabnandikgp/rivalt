import JournalOpenFresh
import PrefundStage

namespace Program.JournalOpenPayment
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
variable {s t u v w : SvmState} {p len pid ix tag size : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {env : Governance.Env} {msg : Bytes} {bump : UInt8} {rows rest out : List Row}
open JournalOpenRule
variable {f : Fixed}
open JournalOpenHeader (Slots slots Images)
variable {q : Slots}
open JournalOpenSeeds (args prepare allocate pay)
open BankSetupMap (Call)
open JournalOpenFresh (Base)
abbrev Allocated := JournalOpenFresh.Allocated

structure Contract (s : SvmState) (q : Slots) (env : Governance.Env)
    (rt : Runtime) (msg : Bytes) (f : Fixed) : Prop extends Base s q env rt msg f where
  positive : f.journal.funds ≠ 0 → PrefundStage.Context s (args s q) q.g q.y q.z q.pid 4 204
    (prepare q) env f.gov.raw f.journal.raw f.sys.raw f.journal.funds (seeds f)

theorem payPositive {current : Ptr} :
    JournalOpen.prefunded q.g q.d q.m q.y q.z q.pid current s =
    PrefundStage.pay q.g q.y q.z q.pid 4 204 current (prepare q) s := rfl

def Tried (s : SvmState) (q : Slots) (f : Fixed) :=
  if f.journal.funds = 0 then ProducerStage.Tried s (args s q) q.g q.y q.z q.pid 4 204 f.journal.raw
  else PrefundStage.Tried s (args s q) q.g q.y q.z q.pid 4 204 f.journal.funds f.journal.raw

variable (h : Contract s q env rt msg f)
include h

theorem reached (rest : List Row) :
    Tried s q f ↔ called rt msg (f.list rest) = true := by
  change _ ↔ (asked rt msg f).isSome = true
  by_cases zero : f.journal.funds = 0
  · rw [Tried,ite_eq_left zero]
    exact JournalOpenFresh.reached h.toBase zero rest
  rw [Tried,ite_eq_right zero,PrefundStage.reached (h.positive zero),Option.isSome_iff_exists]
  apply exists_congr
  intro n
  rw [JournalOpenPlan.askedIff,and_iff_right h.signed,and_iff_right h.different,
    and_iff_right h.head,h.find,reachable,and_iff_left (show f.journal.funds ≠ 0 ∨ vacant f from .inl zero)]
  rfl

theorem paymentFrame (initial : f.journal.funds = 0 → Call s t q.g q.y 204)
    (ok : allocate q s = .ok bump t) : Call s t q.g q.y 204 := by
  by_cases zero : f.journal.funds = 0
  · exact initial zero
  rw [JournalOpenSeeds.branch h.images,ite_eq_right zero,payPositive] at ok
  exact (PrefundStage.allocated (h.positive zero) ok).2.2

theorem funded : (∃ t, allocate q s = .ok bump t) ↔
    proposed rt msg f = some bump ∧ charge rt f ≤ f.gov.funds.toNat := by
  by_cases zero : f.journal.funds = 0
  · exact JournalOpenFresh.funded h.toBase zero
  simp only [JournalOpenSeeds.branch h.images,ite_eq_right zero,payPositive]
  rw [PrefundStage.admissible (h.positive zero),JournalOpenFresh.price h.toBase,h.balance,
    JournalOpenPlan.proposedIff,and_iff_right h.signed,and_iff_right h.different,
    and_iff_right h.head,h.find]
  change (_ ∧ _ ∧ charge rt f ≤ _) ↔ _
  unfold PrefundStage.Asked
  constructor
  · rintro ⟨⟨w,hit⟩,ready,pay⟩
    exact ⟨⟨⟨w,ready⟩,hit⟩,pay⟩
  · rintro ⟨⟨⟨w,ready⟩,hit⟩,pay⟩
    exact ⟨⟨w,hit⟩,ready,pay⟩

theorem transferred (ok : allocate q s = .ok bump t) : Allocated t q f rt := by
  by_cases zero : f.journal.funds = 0
  · exact JournalOpenFresh.transferred h.toBase zero ok
  rw [JournalOpenSeeds.branch h.images,ite_eq_right zero,payPositive] at ok
  have paid := (PrefundStage.allocated (h.positive zero) ok).2.1
  rw [JournalOpenFresh.price h.toBase,h.balance,h.program] at paid
  exact paid

end Program.JournalOpenPayment
