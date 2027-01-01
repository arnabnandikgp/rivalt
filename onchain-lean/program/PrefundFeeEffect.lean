import FeeOpenLate
import FeeOpenHeader
import PrefundFeePayment

namespace Program.PrefundFeeEffect
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open PrefundFeeRule (charge proposed permitted)
open BankSetupMap (Call)
open GovernProof (Success)
open FeeOpenLate (Stored Fresh possible finished)
open PrefundFeePayment (Contract)
variable {s t : SvmState} {x m y z pid ix count : Ptr} {a b d sys : Row} {rt : StartRule.Runtime}
    {msg : Bytes} {bump : UInt8} {env : Governance.Env}

structure Ready (s : SvmState) (x m y z pid ix : Ptr) (env : Governance.Env)
    (rt : StartRule.Runtime) (msg : Bytes) (a b d sys : Row) : Prop where
  payment : Contract s x m y z pid ix env rt msg a b d sys
  response : ∀ t k, PrefundFee.allocate x m y z pid ix s = .ok k t →
    Call s t x y 59 ∧ Fresh t m y pid ix rt msg b

structure Effect (s t : SvmState) (x y pid : Ptr) (rt : StartRule.Runtime)
    (msg : Bytes) (a b d : Row) (bump : UInt8) : Prop where
  steps : ∃ u, Call s u x y 59 ∧
    PrefundBank.Allocated u x y pid 59 a.raw.account.key rt.env.program a.funds.toNat
      (charge rt d) d.funds.toNat ∧
    Stored u t y b msg bump

variable (q : Ready s x m y z pid ix env rt msg a b d sys)
include q

theorem applied (op : PrefundFee.body x m y z pid ix count s = .ok () t) :
    count = 4 ∧ ∃ n, proposed rt msg a b d sys = some n ∧ permitted rt msg a b d ∧
      Effect s t x y pid rt msg a b d n := by
  obtain ⟨n,u,alloc,last⟩ := (bind_ok_iff ..).mp op
  obtain ⟨req,empty,funds⟩ := (PrefundFeePayment.funded q.payment).mp ⟨_,alloc⟩
  obtain ⟨call,fresh⟩ := q.response _ _ alloc
  obtain ⟨size,addr,ver,small,written⟩ := finished fresh last
  exact ⟨size,n,req,⟨empty,funds,addr,ver,small⟩,
    ⟨u,call,PrefundFeePayment.transferred q.payment alloc,written⟩⟩

theorem accepts (req : proposed rt msg a b d sys = some bump) (ok : permitted rt msg a b d) :
    Success (PrefundFee.body x m y z pid ix 4 s) := by
  obtain ⟨u,alloc⟩ := (PrefundFeePayment.funded q.payment).mpr ⟨req,ok.1,ok.2.1⟩
  obtain ⟨post,op⟩ := possible (q.response _ _ alloc).2 z bump ok.2.2
  exact ⟨post,(bind_ok_iff ..).mpr ⟨_,u,alloc,op⟩⟩

end Program.PrefundFeeEffect
