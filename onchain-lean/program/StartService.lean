import StartSpace
import BankFundMeta

namespace Program.StartService
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open StartRule (selected header seeds marginSeeds distinct)
open AccountView (dataPtr ownerPtr)
open BankSetupMap (Service Call Outside)
open StartSeeds (args)
open OwnerPair (program)
open StartSpace (Layout)
open StartEffect (Ready)
open StartHeader (Slots)
variable {s t : SvmState} {x m y pid now ix : Ptr} {a b d sys : Row} {rt : StartRule.Runtime}
    {msg : Bytes} {k : Key} {bump : UInt8} {env : Governance.Env} {z : Ptr}

/-- The bank models the find response, System and read-only destination
semantics, time, stack, and the stored-bump address lookup. A failed
lookup or an underfunded signer is in scope. -/
structure Runtime (s : SvmState) (x m y z pid ix : Ptr) (env : Governance.Env)
    (rt : StartRule.Runtime) (msg : Bytes) (a b d sys : Row) : Prop where
  find : rt.find = env.derive
  program : env.runtime.clearing = rt.env.program
  rate : rt.rate = s.rent.lamportsPerByteYear.toNat
  clock : rt.now = s.unixTimestamp.toBitVec.toInt
  lookup : Service s (args s m ix) x y z pid 3 390 env a.raw d.raw sys.raw (seeds b.raw msg)
  credit : ProducerOpen.Credit s (args s m ix) x y z pid 3 390 d.raw
  response : ∀ t k, OrderStart.allocate x m y z pid ix s = .ok k t →
    Call s t x y 390 ∧ 145 ≤ t.stackSp.toNat ∧ t.stackSp.toNat % 8 = 0 ∧
    t.unixTimestamp = s.unixTimestamp ∧
    RegisterLookup.userResult t m pid = rt.env.derive (marginSeeds b.raw)

variable (service : Runtime s x m y z pid ix env rt msg a b d sys)
    (slots : Slots s x m y z pid rt a b d sys)
    (head : header rt a b) (sel : selected msg) (room : 160 ≤ s.stackSp.toNat)
    (diff : distinct a b d sys) (place : Layout x m y ix b) (bytes : BytesAt s ix msg)
include service slots head sel room diff

theorem payment : StartPayment.Contract s x m y z pid ix env rt msg a b d sys := by
  refine ⟨⟨StartSeeds.built,StartSeeds.layout room _ _,by decide,StartHeader.linked slots,
    head.1,head.2.1,service.lookup,service.credit⟩,service.find,service.program,?_,service.rate,
    sel,diff,head⟩
  exact congrArg UInt64.toNat slots.payer.balance

include place bytes

theorem ready : Ready s x m y z pid ix env rt msg a b d sys := by
  have q := payment service slots head sel room diff
  refine ⟨q,?_⟩
  intro t k ok
  obtain ⟨call,space,aligned,now,lookup⟩ := service.response t k ok
  have alloc := StartPayment.transferred q ok
  have low := slots.low
  have stack := call.stack
  have size : b.raw.data.length = 1698 := head.2.2.2.1
  have ma := slots.margin.info.address
  obtain ⟨floor,coin,left,key,data,right,owner,_,_,target,last⟩ := place
  have margin := BankSetupMap.read call ma.bytes ma.above (by omega) (by rw [width];omega)
  have high : s.stackSp.toNat ≤ (dataPtr m).toNat := by omega
  have keep := BankSetupMap.read call slots.margin.data high (by omega) (by omega)
  refine ⟨call,⟨alloc.signer,⟨by omega,margin⟩,keep,by omega,by omega,
    ⟨by omega,aligned,by omega,by rw [now,service.clock]⟩,space,lookup⟩,
    alloc.zero,by omega,by omega,BankFundMeta.keep bytes ?_,sel.1⟩
  intro j ge _
  apply call.keep j (by omega)
  unfold Outside inSpanNat
  change _ ∧ ¬ ((ownerPtr y).toNat ≤ j.toNat ∧ j.toNat < (ownerPtr y).toNat + (48+390))
  constructor <;> omega

end Program.StartService
