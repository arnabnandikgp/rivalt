import PackedEffect

namespace Program.PackedService
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open PackedRule (pageSeeds positionSeeds)
open PackedPlan (selected number header distinct)
open StartRule (marginSeeds)
open AccountView (keyPtr dataPtr)
open GovernInput (Frame keyAfter below)
open OwnerScratch (keepInput)
open BankSetupMap (Call Service)
open OwnerPair (program)
open PackedHeader (Slots)
open PackedSeeds (args)
open PackedSpace (Layout)
open PackedCover (View Lookup)
open PackedPayment (Contract)
variable {s t u : SvmState} {x m pos y z pid ix : Ptr} {a b c d sys : Row} {msg : Bytes} {k : Key}
    {bump : UInt8} {env : Governance.Env} {rt : StartRule.Runtime} {tail : List Row} {len : Ptr}
    {r : Ptr} {rest : List Row}

/-- The lookup assumptions constrain service answers at the actual calls.
They do not supply a matching address, bump, or successful allocation. -/
structure Runtime (s : SvmState) (x m pos y z r pid ix : Ptr) (env : Governance.Env)
    (rt : StartRule.Runtime) (msg : Bytes) (a b c d sys : Row) (tail : List Row) : Prop where
  find : rt.find = env.derive
  program : env.runtime.clearing = rt.env.program
  rate : rt.rate = s.rent.lamportsPerByteYear.toNat
  clock : rt.now = s.unixTimestamp.toBitVec.toInt
  lookup : Service s (args s m pos ix) x y z pid 4 6349 env a.raw d.raw sys.raw
    (pageSeeds b.raw c.raw (number msg))
  credit : ProducerOpen.Credit s (args s m pos ix) x y z pid 4 6349 d.raw
  response : ∀ t k, PackedStart.allocate x m pos y z pid ix s = .ok k t →
    Call s t x y 6349 ∧ 384 ≤ t.stackSp.toNat ∧ t.stackSp.toNat % 8 = 0 ∧
    t.unixTimestamp = s.unixTimestamp ∧
    RegisterLookup.userResult t m pid = rt.env.derive (marginSeeds b.raw) ∧
    (∀ u, OrderStart.marginKey m pid t = .ok () u →
      OwnerPosition.key u m pos pid = rt.env.derive (positionSeeds b.raw c.raw)) ∧
    (∀ u, PackedGrant.check x m pos pid ix rt.env.height t = .ok (number msg) u →
      Lookup u r pid rt b c (number msg) tail)

variable (svc : Runtime s x m pos y z r pid ix env rt msg a b c d sys tail)
    (rows : Slots s x m pos y z pid rt a b c d sys)
    (head : header rt a b c) (sel : selected msg) (room : 160 ≤ s.stackSp.toNat)
    (diff : distinct a b c d sys) (place : Layout x m pos y z ix b c) (bytes : BytesAt s ix msg)
include svc rows head sel room diff

theorem payment : Contract s x m pos y z pid ix env rt msg a b c d sys := by
  refine ⟨⟨PackedSeeds.built,PackedSeeds.layout room _ _ _,by decide,StartHeader.linked rows.base,
    head.1.1,head.1.2.1,svc.lookup,svc.credit⟩,svc.find,svc.program,?_,svc.rate,sel,diff,head⟩
  exact congrArg UInt64.toNat rows.base.payer.balance

include place bytes

theorem afterCall (op : PackedStart.allocate x m pos y z pid ix s = .ok bump t) :
    Call s t x y 6349 ∧ PackedParents.Context t x m pos pid rt a b c ∧
    PackedWrite.Sources t x m pos y ix a b c msg ∧ t.stackSp.toNat ≤ (dataPtr y).toNat ∧
    ∀ u, PackedGrant.check x m pos pid ix rt.env.height t = .ok (number msg) u →
      Frame t u 264 → View u m pos pid rt b c ∧ Lookup u r pid rt b c (number msg) tail := by
  have q := payment svc rows head sel room diff
  obtain ⟨call,space,aligned,now,lookup,position,sibling⟩ := svc.response _ _ op
  have alloc := PackedPayment.transferred q op
  have low := rows.base.low
  have stack := call.stack
  have size : b.raw.data.length = 1698 := head.1.2.2.2.1
  have len : c.raw.data.length = 157 := head.2.2.1
  have ma := rows.base.margin.info.address
  have ip := rows.position.info.address
  have rest := PackedSpace.suffix place low call (BankObserved.initial t)
  obtain ⟨⟨floor,coin,left,key,data,right,owner,_,_,target,last⟩,payer,mid,k2,d2,last2,_,endAt⟩ := place
  have mKey : Address.Stored t (keyPtr m) b.raw.account.key :=
    ⟨by omega,BankSetupMap.read call ma.bytes ma.above (by omega) (by rw [width];omega)⟩
  have iKey : Address.Stored t (keyPtr pos) c.raw.account.key :=
    ⟨by omega,BankSetupMap.read call ip.bytes ip.above (by omega) (by rw [width];omega)⟩
  have keep := BankSetupMap.read call rows.base.margin.data (by omega) (by omega) (by omega)
  have iso := BankSetupMap.read call rows.position.data (by omega) (by omega) (by omega)
  refine ⟨call,⟨⟨alloc.signer,mKey,keep,by omega,by omega,
    ⟨by omega,aligned,by omega,by rw [now,svc.clock]⟩,by omega,lookup⟩,
    iKey,by omega,iso,len,by omega,position⟩,
    ⟨alloc.signer.bytes,mKey.bytes,iKey.bytes,by omega,by omega,by omega,alloc.zero,
      BankFundMeta.keep bytes (fun _ ge _ => rest.same _ (by omega)),sel.1,by omega⟩,by omega,?_⟩
  intro u auth f
  have lev := f.level
  exact ⟨⟨keyAfter mKey f,keyAfter iKey f,keepInput iso (by omega) (below f),
    by omega,len,keyAfter alloc.id f,by omega,by omega⟩,sibling u auth⟩

end Program.PackedService
