import LaneCashClaimClose

namespace Program.LaneCashClaimStart
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open Governance (asBytes field)
open EventBuffer FundBuffer
open LaneEndEventWord (putWord putByte)
open LaneCashWire (Accounts)
open LaneCashPlan (Plan)
variable {s t u : SvmState} {ctx p r m b key prior rev : Ptr}
    {ma pos record : Raw} {xs ys : Bytes} {cap n : Nat} {a : Accounts} {plan : Plan}

open LaneCashClaimBuffer (tag)
variable {k : Key} {seq v : Ptr}

structure Inputs (s : SvmState) (ctx m p : Ptr) (k : Key) (ma pos : Raw) : Prop where
  room : 296 ≤ s.stackSp.toNat
  key : LaneCashEventKey.KeySource s ctx k
  margin : Source s m ma.data
  position : Source s p pos.data
  ms : 74 ≤ ma.data.length
  ps : pos.data.length = 157

def payload (k : Key) (ma pos : Raw) (seq : Ptr) :=
  encode 8 tag.toNat ++ [7] ++ field ma 10 32 ++ field pos 53 4 ++ asBytes k ++
    field ma 42 32 ++ encode 8 (seq+1).toNat ++ field pos 129 8 ++ field pos 57 8

def body (b ctx m p seq : Ptr) : SolanaM Unit := do
  let e := b+16
  memcpy (e+9) (m+10) 32
  memcpy (e+41) (p+53) 4
  (do memcpy (e+45) (← loadU64 ctx 16) 32)
  memcpy (e+77) (m+42) 32
  storeU64 e 109 (seq+1)
  (do storeU64 e 117 (← loadU64 p 129))
  (do storeU64 e 125 (← loadU64 p 57))

theorem run (h : Inputs s ctx m p k ma pos)
    (pre : Prefix 296 s t b (headerBytes b v tag) 9) (seq : Ptr) :
    ∃ u, body b ctx m p seq t = .ok () u ∧
      Prefix 296 s u b (descriptor b v ++ payload k ma pos seq) 133 := by
  have ps := h.ps
  have ms := h.ms
  obtain ⟨s1,op1,b1⟩ := pre.field h.margin 10 32 (by omega)
  obtain ⟨s2,op2,b2⟩ := b1.field h.position 53 4 (by omega)
  obtain ⟨s3,op3,b3⟩ := LaneCashEventKey.copy h.key b2
  obtain ⟨s4,op4,b4⟩ := b3.field h.margin 42 32 (by omega)
  obtain ⟨s5,op5,b5⟩ := putWord b4 (seq+1)
  obtain ⟨s6,op6,b6⟩ := b5.word h.position 129 (by omega)
  obtain ⟨s7,op7,b7⟩ := b6.word h.position 57 (by omega)
  refine ⟨s7,?_,?_⟩
  case refine_2 =>
    simp only [payload,field,List.append_assoc]
    simp only [headerBytes,List.append_assoc] at b7
    exact b7
  unfold body
  refine (bind_ok_iff ..).mpr ⟨(),_,op1,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op2,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op3,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op4,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op5,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op6,?_⟩
  exact op7

theorem stable (b ctx m p seq : Ptr) : CollectLogLevel.Stable (body b ctx m p seq) := by
  unfold body
  refine CollectLogLevel.bind (CollectLogLevel.copy _ _ _) ?_
  intro _
  refine CollectLogLevel.bind (CollectLogLevel.copy _ _ _) ?_
  intro _
  refine CollectLogLevel.bind (LaneCashEventKey.level _ _ _) ?_
  intro _
  refine CollectLogLevel.bind (CollectLogLevel.copy _ _ _) ?_
  intro _
  refine CollectLogLevel.bind (by intro s x t h;cases h;rfl) ?_
  intro _
  refine CollectLogLevel.bind (LaneCashEventKey.word _ _ _ _) ?_
  intro _
  exact LaneCashEventKey.word _ _ _ _

end Program.LaneCashClaimStart
