import StartLate

namespace Program.StartEffect
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open StartRule (cost created proposed fresh permitted)
open AccountView (keyPtr dataPtr)
open GovernInput (Frame keyAfter below)
open BankSetupMap (Call)
open OwnerScratch (keepInput)
open GovernProof (Success)
open StartLate (finish Conditions)
open FundChunk (Chunk)
open StartPayment (Contract)
variable {s t u : SvmState} {x m y pid n ix : Ptr} {a b d sys : Row} {rt : StartRule.Runtime}
    {msg : Bytes} {k : Key} {bump : UInt8} {env : Governance.Env} {z : Ptr} {post : SvmState}
    {count height : Ptr}

/-- The first state here is after successful allocation and before the
stored margin address check. All later scratch writes stay below the input. -/
structure Fresh (s : SvmState) (x m y pid ix : Ptr) (rt : StartRule.Runtime)
    (msg : Bytes) (a b : Row) : Prop where
  context : StartLate.Context s x m pid rt a b
  zero : BytesAt s (dataPtr y) (List.replicate 390 0)
  before : (keyPtr m).toNat + 32 ≤ (dataPtr y).toNat
  after : (dataPtr y).toNat + 390 ≤ ix.toNat
  message : BytesAt s ix msg
  wide : 16 ≤ msg.length

def Stored (s t : SvmState) (y : Ptr) (b : Row) (msg : Bytes) (bump : UInt8) : Prop :=
  ∃ u, Frame s u 144 ∧ Chunk u t (dataPtr y) 390 (created b.raw msg bump)

theorem write (q : Fresh s x m y pid ix rt msg a b) (f : Frame s u 144) (bump : UInt8) :
    ∃ t, OrderStart.write m y ix bump u = .ok () t ∧
      Chunk u t (dataPtr y) 390 (created b.raw msg bump) := by
  have key := q.context.margin
  have hi := key.above
  have edge := q.before
  have later := q.after
  exact StartWrite.record (keyAfter key f).bytes edge (keepInput q.zero (by omega) (below f))
    (keepInput q.message (by omega) (below f)) q.wide later bump

theorem finished (q : Fresh s x m y pid ix rt msg a b)
    (ok : finish x m y z pid ix count rt.env.height bump s = .ok () t) :
    count = 4 ∧ Conditions rt a b ∧ Stored s t y b msg bump := by
  obtain ⟨four,u,op,wrote⟩ := StartLate.gate.mp ok
  have c := StartLate.access q.context
  have f := c.frame u op
  obtain ⟨post,step,save⟩ := write q f bump
  rw [step] at wrote
  cases wrote
  exact ⟨four,c.iff.mp ⟨_,op⟩,u,f,save⟩

theorem possible (q : Fresh s x m y pid ix rt msg a b) (z : Ptr) (bump : UInt8)
    (ok : Conditions rt a b) :
    Success (finish x m y z pid ix 4 rt.env.height bump s) := by
  have c := StartLate.access q.context
  obtain ⟨u,op⟩ := c.iff.mpr ok
  obtain ⟨post,step,_⟩ := write q (c.frame u op) bump
  exact ⟨post,StartLate.gate.mpr ⟨rfl,u,op,step⟩⟩

def body (x m y z pid ix count height : Ptr) : SolanaM Unit := do
  let bump ← OrderStart.allocate x m y z pid ix
  finish x m y z pid ix count height bump

structure Ready (s : SvmState) (x m y z pid ix : Ptr) (env : Governance.Env)
    (rt : StartRule.Runtime) (msg : Bytes) (a b d sys : Row) : Prop where
  payment : Contract s x m y z pid ix env rt msg a b d sys
  response : ∀ t k, OrderStart.allocate x m y z pid ix s = .ok k t →
    Call s t x y 390 ∧ Fresh t x m y pid ix rt msg a b

structure Effect (s t : SvmState) (x y pid : Ptr) (rt : StartRule.Runtime)
    (msg : Bytes) (a b : Row) (bump : UInt8) : Prop where
  steps : ∃ u, Call s u x y 390 ∧
    CreateBank.Allocated u x y pid 390 a.raw.account.key rt.env.program a.funds.toNat (cost rt) ∧
    Stored u t y b msg bump

variable (q : Ready s x m y z pid ix env rt msg a b d sys)
include q

theorem applied (op : body x m y z pid ix count rt.env.height s = .ok () t) :
    count = 4 ∧ ∃ n, proposed rt msg a b d sys = some n ∧ permitted rt a b ∧
      Effect s t x y pid rt msg a b n := by
  obtain ⟨n,u,alloc,last⟩ := (bind_ok_iff ..).mp op
  obtain ⟨req,funds⟩ := (StartPayment.funded q.payment).mp ⟨_,alloc⟩
  obtain ⟨call,fresh⟩ := q.response _ _ alloc
  obtain ⟨size,conds,written⟩ := finished fresh last
  exact ⟨size,n,req,⟨funds,conds⟩,⟨u,call,StartPayment.transferred q.payment alloc,written⟩⟩

theorem accepts (req : proposed rt msg a b d sys = some bump) (ok : permitted rt a b) :
    Success (body x m y z pid ix 4 rt.env.height s) := by
  obtain ⟨u,alloc⟩ := (StartPayment.funded q.payment).mpr ⟨req,ok.1⟩
  obtain ⟨post,op⟩ := possible (q.response _ _ alloc).2 z bump ok.2
  exact ⟨post,(bind_ok_iff ..).mpr ⟨_,u,alloc,op⟩⟩

end Program.StartEffect
