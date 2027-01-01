import LaneCashClaimStart

namespace Program.LaneCashClaimBody
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open Governance (asBytes field)
open EventBuffer FundBuffer
open LaneEndEventWord (putWord putByte)
open LaneCashWire (Accounts)
open LaneCashPlan (Plan)
variable {s t u : SvmState} {ctx p r m b key prior rev : Ptr}
    {ma pos record : Raw} {xs ys : Bytes} {cap n : Nat} {a : Accounts} {plan : Plan}

open Cross (enc)
variable {v : Ptr}

def rates (plan : Plan) := enc 16 plan.price ++ enc 16 plan.index
def values (plan : Plan) :=
  enc 16 plan.position.checkpoint ++ enc 16 plan.position.trading ++ enc 16 plan.position.funding
def amounts (plan : Plan) := encode 16 plan.credit ++ encode 16 plan.dust

structure Inputs (s : SvmState) (ctx p : Ptr) (pos : Raw) (plan : Plan) : Prop where
  position : Source s p pos.data
  ps : pos.data.length = 157
  rate : Source s (ctx+432) (rates plan)
  row : Source s (ctx+160) (values plan)
  payment : Source s (ctx+208) (amounts plan)

def payload (pos : Raw) (plan : Plan) :=
  rates plan ++ field pos 65 16 ++ values plan ++ field pos 45 8 ++ amounts plan

def body (b ctx p : Ptr) : SolanaM Unit := do
  let e := b+16
  memcpy (e+133) (ctx+432) 32
  memcpy (e+165) (p+65) 16
  memcpy (e+181) (ctx+160) 48
  (do storeU64 e 229 (← loadU64 p 45))
  memcpy (e+237) (ctx+208) 32

theorem run (h : Inputs s ctx p pos plan)
    (pre : Prefix 296 s t b (descriptor b v ++ xs) 133) :
    ∃ u, body b ctx p t = .ok () u ∧
      Prefix 296 s u b (descriptor b v ++ (xs ++ payload pos plan)) 269 := by
  have ps := h.ps
  obtain ⟨s1,op1,b1⟩ := pre.copy h.rate 32 (by simp [rates,enc,width])
  obtain ⟨s2,op2,b2⟩ := b1.field h.position 65 16 (by omega)
  obtain ⟨s3,op3,b3⟩ := b2.copy h.row 48 (by simp [values,enc,width])
  obtain ⟨s4,op4,b4⟩ := b3.word h.position 45 (by omega)
  obtain ⟨s5,op5,b5⟩ := b4.copy h.payment 32 (by simp [amounts,width])
  refine ⟨s5,?_,?_⟩
  case refine_2 =>
    simp only [payload,field,List.append_assoc]
    simp only [List.append_assoc] at b5
    exact b5
  unfold body
  refine (bind_ok_iff ..).mpr ⟨(),_,op1,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op2,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op3,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op4,?_⟩
  exact op5

theorem stable (b ctx p : Ptr) : CollectLogLevel.Stable (body b ctx p) := by
  unfold body
  refine CollectLogLevel.bind (CollectLogLevel.copy _ _ _) ?_
  intro _
  refine CollectLogLevel.bind (CollectLogLevel.copy _ _ _) ?_
  intro _
  refine CollectLogLevel.bind (CollectLogLevel.copy _ _ _) ?_
  intro _
  refine CollectLogLevel.bind (LaneCashEventKey.word _ _ _ _) ?_
  intro _
  exact CollectLogLevel.copy _ _ _

end Program.LaneCashClaimBody
