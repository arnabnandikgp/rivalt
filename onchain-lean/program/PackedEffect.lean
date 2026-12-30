import PackedCover

namespace Program.PackedEffect
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open PackedRule (reconciled)
open PackedPlan (number cost proposed permitted created)
open AccountView (dataPtr)
open GovernInput (Frame keyAfter below compose)
open CollectSequence (bind)
open FundChunk (Chunk)
open GovernProof (Success)
open OwnerScratch (keepInput)
open GovernCheck (Spec)
open BankSetupMap (Call)
open PackedExplain (depth)
open PackedPayment (Contract)
variable {s t u v w post : SvmState} {x m pos y z pid ix count height : Ptr} {a b c d sys : Row}
    {msg : Bytes} {k : Key} {bump : UInt8} {env : Governance.Env} {rt : StartRule.Runtime}
    {tail : List Row} {n : UInt8} {used : Nat} {out : List Row}

def body (x m pos y z pid ix count height : Ptr) : SolanaM Unit := do
  let k ← PackedStart.allocate x m pos y z pid ix
  let n ← PackedGrant.check x m pos pid ix height
  PackedStart.explain z m pos pid count n
  PackedStart.write x m pos y ix k

structure Fresh (s : SvmState) (x m pos y z pid ix count : Ptr)
    (rt : StartRule.Runtime) (msg : Bytes) (a b c : Row) (tail : List Row) : Prop where
  context : PackedParents.Context s x m pos pid rt a b c
  source : PackedWrite.Sources s x m pos y ix a b c msg
  above : s.stackSp.toNat ≤ (dataPtr y).toNat
  explain : ∀ u, PackedGrant.check x m pos pid ix rt.env.height s = .ok (number msg) u →
    Frame s u 264 → Spec u (PackedStart.explain z m pos pid count (number msg) u)
      (depth tail) (reconciled rt b.raw c.raw (number msg) tail = true)

theorem copied (q : Fresh s x m pos y z pid ix count rt msg a b c tail) (f : Frame s u used) :
    PackedWrite.Sources u x m pos y ix a b c msg :=
  ⟨(keyAfter q.context.base.payer f).bytes,(keyAfter q.context.base.margin f).bytes,
    (keyAfter q.context.position f).bytes,q.source.first,q.source.second,q.source.third,
    keepInput q.source.blank q.above (below f),
    keepInput q.source.signed (by have := q.above;have := q.source.last;omega) (below f),
    q.source.wide,q.source.last⟩

structure Ready (s : SvmState) (x m pos y z pid ix count : Ptr) (env : Governance.Env)
    (rt : StartRule.Runtime) (msg : Bytes) (a b c d sys : Row) (tail : List Row) : Prop where
  payment : Contract s x m pos y z pid ix env rt msg a b c d sys
  response : ∀ t k, PackedStart.allocate x m pos y z pid ix s = .ok k t →
    Call s t x y 6349 ∧ Fresh t x m pos y z pid ix count rt msg a b c tail

structure Effect (s t : SvmState) (x y pid : Ptr) (rt : StartRule.Runtime)
    (msg : Bytes) (a b c : Row) (tail : List Row) (bump : UInt8) : Prop where
  steps : ∃ u, Call s u x y 6349 ∧
    CreateBank.Allocated u x y pid 6349 a.raw.account.key rt.env.program a.funds.toNat (cost rt) ∧
    ∃ v, Frame u v (264 + depth tail) ∧ Chunk v t (dataPtr y) 6349 (created a b c msg bump)

variable (q : Ready s x m pos y z pid ix count env rt msg a b c d sys tail)
include q

theorem applied (op : body x m pos y z pid ix count rt.env.height s = .ok () t) :
    ∃ k, proposed rt msg a b c d sys = some k ∧ permitted rt msg a b c ∧
      reconciled rt b.raw c.raw (number msg) tail = true ∧ Effect s t x y pid rt msg a b c tail k := by
  simp only [body,bind_ok_iff,OwnerContext.one] at op
  obtain ⟨k,u,alloc,n,v,auth,w,accounted,write⟩ := op
  obtain ⟨req,funds⟩ := (PackedPayment.funded q.payment).mp ⟨_,alloc⟩
  obtain ⟨call,f⟩ := q.response _ _ alloc
  have hi := f.above
  have last := f.source.last
  obtain ⟨parents,ctrl,rfl,first⟩ :=
    PackedGrant.checked f.context f.source.signed (by omega) f.source.wide auth
  have claims := f.explain _ auth first
  have frame := compose first (claims.frame _ accounted)
  obtain ⟨post,done,out⟩ := PackedWrite.written (copied f frame) k
  rw [done] at write
  cases write
  exact ⟨k,req,PackedGrant.priceAndChecks.mpr ⟨funds,parents,ctrl⟩,claims.iff.mp ⟨_,accounted⟩,
    ⟨u,call,PackedPayment.transferred q.payment alloc,w,frame,out⟩⟩

theorem accepts (req : proposed rt msg a b c d sys = some bump) (ok : permitted rt msg a b c)
    (accounted : reconciled rt b.raw c.raw (number msg) tail = true) :
    Success (body x m pos y z pid ix count rt.env.height s) := by
  obtain ⟨funds,parents,ctrl⟩ := PackedGrant.priceAndChecks.mp ok
  obtain ⟨u,alloc⟩ := (PackedPayment.funded q.payment).mpr ⟨req,funds⟩
  have f := (q.response _ _ alloc).2
  have hi := f.above
  have last := f.source.last
  obtain ⟨v,auth⟩ :=
    PackedGrant.possible f.context f.source.signed (by omega) f.source.wide parents ctrl
  have first := (PackedGrant.checked f.context f.source.signed (by omega) f.source.wide auth).2.2.2
  have claims := f.explain _ auth first
  obtain ⟨w,done⟩ := claims.iff.mpr accounted
  obtain ⟨post,write,_⟩ := PackedWrite.written (copied f (compose first (claims.frame _ done))) bump
  exact ⟨post,by rw [body,bind alloc,bind auth,bind done];exact write⟩

end Program.PackedEffect
