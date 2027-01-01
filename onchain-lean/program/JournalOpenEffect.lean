import JournalOpenWrite

namespace Program.JournalOpenEffect
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open AccountView (dataPtr ownerPtr)
open CollectSequence (bind)
open OwnerPair (program)
variable {s t u v w : SvmState} {p len pid ix tag size : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {env : Governance.Env} {msg : Bytes} {bump : UInt8} {rows rest out : List Row}
open JournalOpenRule
variable {f : Fixed}
open JournalOpenHeader (Slots slots Images)
variable {q : Slots}
open JournalOpenSeeds (args allocate pay)
open GovernInput (Frame below)
open BankSetupMap (Outside Call)
open JournalOpenSpace (Layout)
open GovernCheck (Spec)
open JournalOpenParents (Responses)
open JournalOpenPayment (Contract Allocated)
open FundChunk (Chunk)
open GovernProof (Success)
variable {count : Ptr}
open JournalOpenWrite (finish)

def body (q : Slots) (len count : Ptr) : SolanaM Unit := do
  let b ← allocate q
  JournalOpenParents.run q
  finish q len count b

structure Service (s : SvmState) (q : Slots) (env : Governance.Env) (rt : Runtime)
    (f : Fixed) : Prop where
  find : rt.find = env.derive
  program : env.runtime.clearing = rt.env.program
  rate : rt.rate = s.rent.lamportsPerByteYear.toNat
  lookup : f.journal.funds = 0 → BankSetupMap.Service s (args s q) q.g q.y q.z q.pid 4 204 env f.gov.raw
    f.journal.raw f.sys.raw (seeds f)
  credit : f.journal.funds = 0 → ProducerOpen.Credit s (args s q) q.g q.y q.z q.pid 4 204 f.journal.raw
  funded : f.journal.funds ≠ 0 → PrefundStage.Service s (args s q) q.g q.y q.z q.pid 4 204 env
    f.gov.raw f.journal.raw f.sys.raw f.journal.funds (seeds f)
  response : ∀ t k, allocate q s = .ok k t →
    (f.journal.funds = 0 → Call s t q.g q.y 204) ∧ 336 ≤ t.stackSp.toNat ∧ Responses t q rt f

structure Ready (s : SvmState) (q : Slots) (env : Governance.Env) (rt : Runtime)
    (msg : Bytes) (f : Fixed) : Prop where
  payment : Contract s q env rt msg f
  response : ∀ t k, allocate q s = .ok k t →
    Call s t q.g q.y 204 ∧ 336 ≤ t.stackSp.toNat ∧ Responses t q rt f
  images : Images s q rt f
  layout : Layout q f
  signed : BytesAt s q.ix msg

theorem prepared (service : Service s q env rt f) (im : Images s q rt f)
    (head : header rt f) (sel : selected msg) (room : 160 ≤ s.stackSp.toNat)
    (diff : distinct f = true) (place : Layout q f) (bytes : BytesAt s q.ix msg) :
    Ready s q env rt msg f := by
  have pay : Contract s q env rt msg f := by
    refine ⟨⟨?_,service.find,service.program,congrArg UInt64.toNat im.payer.balance,service.rate,
      sel,diff,head,im⟩,?_⟩
    · intro zero
      exact ⟨JournalOpenSeeds.built,JournalOpenSeeds.layout room _,by decide,
        JournalOpenHeader.linked im,head.1,head.2.1,service.lookup zero,service.credit zero⟩
    · intro positive
      exact ⟨JournalOpenSeeds.built,JournalOpenSeeds.layout room _,by decide,
        JournalOpenHeader.linked im,head.1,head.2.1,positive,head.2.2.2.2.2.2,service.funded positive⟩
  refine ⟨pay,?_,im,place,bytes⟩
  intro t k ok
  obtain ⟨fresh,later⟩ := service.response _ _ ok
  exact ⟨JournalOpenPayment.paymentFrame pay fresh ok,later⟩

structure Effect (s t : SvmState) (q : Slots) (rt : Runtime) (msg : Bytes)
    (f : Fixed) (bump : UInt8) : Prop where
  steps : ∃ u v, Call s u q.g q.y 204 ∧ Allocated u q f rt ∧ Frame u v 336 ∧
    Chunk v t (dataPtr q.y) 204 (created f msg bump)

variable (h : Ready s q env rt msg f)
include h

theorem stage (ok : allocate q s = .ok bump t) :
    Spec t (JournalOpenParents.run q t) 336 (parents rt f) := by
  obtain ⟨call,room,resp⟩ := h.response _ _ ok
  exact JournalOpenParents.checked (JournalOpenParents.prepared h.images h.layout call)
    h.payment.head (JournalOpenPayment.transferred h.payment ok).signer resp room

theorem later (ok : allocate q s = .ok bump t) (fr : Frame t u 336) :
    BytesAt u q.ix msg ∧
    (16 ≤ msg.length → ∃ v, JournalOpen.write q.d q.m q.i q.y q.ix bump u = .ok () v ∧
      Effect s v q rt msg f bump) := by
  have call := (h.response _ _ ok).1
  have alloc := JournalOpenPayment.transferred h.payment ok
  have low := h.images.low
  have level := call.stack
  have mid := h.layout.cfg
  have floor := h.layout.low
  have coin := h.layout.coin
  have off := h.layout.owner
  have last := h.layout.last
  have start := h.layout.target
  obtain ⟨left,sep,right⟩ := mid
  have signed : BytesAt t q.ix msg := by
    apply BankFundMeta.keep h.signed
    intro j ge _
    apply call.keep j (by omega)
    unfold Outside inSpanNat
    change _ ∧ ¬ ((ownerPtr q.y).toNat ≤ j.toNat ∧ j.toNat < (ownerPtr q.y).toNat + (48+204))
    constructor <;> omega
  have sign := OwnerScratch.keepInput signed (by omega) (below fr)
  refine ⟨sign,?_⟩
  intro wide
  have zero : BytesAt t (dataPtr q.y) (List.replicate 204 0) := alloc.zero
  have pars := (JournalOpenParents.prepared h.images h.layout call).later fr
  obtain ⟨v,write,save⟩ := JournalOpenWrite.written pars h.layout
    (OwnerScratch.keepInput zero (by omega) (below fr)) sign wide bump
  exact ⟨v,write,⟨t,u,call,alloc,fr,save⟩⟩

variable (sz : msg.length = len.toNat)
include sz

theorem applied (op : body q len count s = .ok () t) :
    count = 7 ∧ ∃ n, proposed rt msg f = some n ∧ permitted rt msg f ∧ Effect s t q rt msg f n := by
  rw [body,bind_ok_iff] at op
  obtain ⟨n,u,alloc,last⟩ := op
  obtain ⟨req,funds⟩ := (JournalOpenPayment.funded h.payment).mp ⟨_,alloc⟩
  rw [bind_ok_iff,OwnerContext.one] at last
  obtain ⟨v,check,step⟩ := last
  have spec := stage h alloc
  obtain ⟨sign,put⟩ := later h alloc (spec.frame v check)
  obtain ⟨seven,limit,wrote⟩ := (JournalOpenWrite.gate sign sz).mp step
  obtain ⟨post,hit,effect⟩ := put limit.1
  rw [hit] at wrote
  cases wrote
  exact ⟨seven,n,req,⟨funds,spec.iff.mp ⟨v,check⟩,limit⟩,effect⟩

theorem accepts (req : proposed rt msg f = some bump) (ok : permitted rt msg f) :
    Success (body q len 7 s) := by
  obtain ⟨t,alloc⟩ := (JournalOpenPayment.funded h.payment).mpr ⟨req,ok.1⟩
  have spec := stage h alloc
  obtain ⟨u,check⟩ := spec.iff.mpr ok.2.1
  obtain ⟨sign,put⟩ := later h alloc (spec.frame u check)
  obtain ⟨v,hit,_⟩ := put ok.2.2.1
  refine ⟨v,?_⟩
  rw [body,bind alloc,bind check]
  exact (JournalOpenWrite.gate sign sz).mpr ⟨rfl,ok.2.2,hit⟩

end Program.JournalOpenEffect
