import PrefundFeeEffect
import StartSpace
import BankFundMeta

namespace Program.PrefundFeeService
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open FeeOpenRule (selected header seeds marketSeeds)
open StartRule (distinct)
open AccountView (dataPtr ownerPtr)
open BankSetupMap (Service Call Outside)
open FeeOpenSeeds (args)
open StartSpace (Layout)
open PrefundFeeEffect (Ready)
open StartHeader (Slots)
variable {s : SvmState} {x m y pid ix z : Ptr} {a b d sys : Row} {rt : StartRule.Runtime}
    {msg : Bytes} {env : Governance.Env}

/-- The runtime supplies address responses, the linear rent profile,
System semantics for both funding paths and the post-call stack bound.
No successful address match, signer privilege or funding is assumed. -/
structure Runtime (s : SvmState) (x m y z pid ix : Ptr) (env : Governance.Env)
    (rt : StartRule.Runtime) (msg : Bytes) (a b d sys : Row) : Prop where
  find : rt.find = env.derive
  program : env.runtime.clearing = rt.env.program
  rate : rt.rate = s.rent.lamportsPerByteYear.toNat
  first : d.funds = 0 → FeeOpenService.Runtime s x m y z pid ix env rt msg a b d sys
  prior : d.funds ≠ 0 → PrefundStage.Service s (args s m ix) x y z pid 3 59 env a.raw d.raw
    sys.raw d.funds (seeds b.raw msg)
  response : d.funds ≠ 0 → ∀ t k, PrefundFee.allocate x m y z pid ix s = .ok k t →
    88 ≤ t.stackSp.toNat ∧ GovernLookup.marketResult t m pid = rt.env.derive (marketSeeds b.raw)

variable (service : Runtime s x m y z pid ix env rt msg a b d sys)
    (slots : Slots s x m y z pid rt a b d sys)
    (head : header rt a b) (sel : selected msg) (room : 160 ≤ s.stackSp.toNat)
    (diff : distinct a b d sys) (place : Layout x m y ix b) (bytes : BytesAt s ix msg)
include service slots head sel room diff

theorem payment : PrefundFeePayment.Contract s x m y z pid ix env rt msg a b d sys := by
  refine ⟨fun h => FeeOpenService.payment (service.first h) slots head sel room diff,?_,
    StartHeader.linked slots,service.find,service.program,congrArg UInt64.toNat slots.payer.balance,
    service.rate,sel,diff,head⟩
  intro h good
  exact ⟨FeeOpenSeeds.built,FeeOpenSeeds.layout room _ _,by decide,StartHeader.linked slots,
    head.1,head.2.1,h,good,service.prior h⟩

include place bytes

theorem ready : Ready s x m y z pid ix env rt msg a b d sys := by
  have q := payment service slots head sel room diff
  refine ⟨q,?_⟩
  intro t k ok
  by_cases h : d.funds = 0
  · rw [PrefundFeePayment.zero q h] at ok
    exact (FeeOpenService.ready (service.first h) slots head sel room diff place bytes).response _ _ ok
  obtain ⟨good,step⟩ := (PrefundFeePayment.positive q h).mp ok
  have call := (PrefundStage.allocated (q.stage h good) step).2.2
  obtain ⟨space,lookup⟩ := service.response h t k ok
  have alloc := PrefundFeePayment.transferred q ok
  have low := slots.low
  have stack := call.stack
  have size : 83 ≤ b.raw.data.length := head.2.2.2.1
  have market := slots.margin.info.address
  obtain ⟨floor,coin,left,key,data,right,owner,_,_,target,last⟩ := place
  have addr := BankSetupMap.read call market.bytes market.above (by omega) (by rw [width];omega)
  have high : s.stackSp.toNat ≤ (dataPtr m).toNat := by omega
  have keep := BankSetupMap.read call slots.margin.data high (by omega) (by omega)
  refine ⟨call,⟨by omega,addr⟩,keep,by omega,size,space,lookup,
    alloc.zero,by omega,by omega,BankFundMeta.keep bytes ?_,sel.1⟩
  intro j ge _
  apply call.keep j (by omega)
  unfold Outside inSpanNat
  change _ ∧ ¬ ((ownerPtr y).toNat ≤ j.toNat ∧ j.toNat < (ownerPtr y).toNat + (48+59))
  constructor <;> omega

end Program.PrefundFeeService
