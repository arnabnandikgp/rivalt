import FeeOpenEffect
import StartSpace
import BankFundMeta

namespace Program.FeeOpenService
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open FeeOpenRule (selected header seeds marketSeeds)
open StartRule (distinct)
open AccountView (dataPtr ownerPtr)
open BankSetupMap (Service Call Outside)
open FeeOpenSeeds (args)
open StartSpace (Layout)
open FeeOpenEffect (Ready)
open StartHeader (Slots)
variable {s : SvmState} {x m y pid ix z : Ptr} {a b d sys : Row} {rt : StartRule.Runtime}
    {msg : Bytes} {env : Governance.Env}

/-- The runtime supplies address responses, the linear rent profile,
System semantics for a fresh account and the post-call stack bound.
No successful address match, signer privilege or funding is assumed. -/
structure Runtime (s : SvmState) (x m y z pid ix : Ptr) (env : Governance.Env)
    (rt : StartRule.Runtime) (msg : Bytes) (a b d sys : Row) : Prop where
  find : rt.find = env.derive
  program : env.runtime.clearing = rt.env.program
  rate : rt.rate = s.rent.lamportsPerByteYear.toNat
  lookup : Service s (args s m ix) x y z pid 3 59 env a.raw d.raw sys.raw (seeds b.raw msg)
  credit : ProducerOpen.Credit s (args s m ix) x y z pid 3 59 d.raw
  response : ∀ t k, FeeOpen.allocate x m y z pid ix s = .ok k t →
    Call s t x y 59 ∧ 88 ≤ t.stackSp.toNat ∧
    GovernLookup.marketResult t m pid = rt.env.derive (marketSeeds b.raw)

variable (service : Runtime s x m y z pid ix env rt msg a b d sys)
    (slots : Slots s x m y z pid rt a b d sys)
    (head : header rt a b) (sel : selected msg) (room : 160 ≤ s.stackSp.toNat)
    (diff : distinct a b d sys) (place : Layout x m y ix b) (bytes : BytesAt s ix msg)
include service slots head sel room diff

theorem payment : FeeOpenPayment.Contract s x m y z pid ix env rt msg a b d sys := by
  refine ⟨⟨FeeOpenSeeds.built,FeeOpenSeeds.layout room _ _,by decide,StartHeader.linked slots,
    head.1,head.2.1,service.lookup,service.credit⟩,service.find,service.program,?_,service.rate,
    sel,diff,head⟩
  exact congrArg UInt64.toNat slots.payer.balance

include place bytes

theorem ready : Ready s x m y z pid ix env rt msg a b d sys := by
  have q := payment service slots head sel room diff
  refine ⟨q,?_⟩
  intro t k ok
  obtain ⟨call,space,lookup⟩ := service.response t k ok
  have alloc := FeeOpenPayment.transferred q ok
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

end Program.FeeOpenService
