import LaneCashEventKey

namespace Program.LaneCashFraction
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open Governance (asBytes field)
open EventBuffer FundBuffer
open LaneEndEventWord (putWord putByte)
open LaneCashWire (Accounts)
open LaneCashPlan (Plan)
variable {s t u : SvmState} {ctx p r m b key prior rev : Ptr}
    {ma pos record : Raw} {xs ys : Bytes} {cap n : Nat} {a : Accounts} {plan : Plan}

abbrev tag : Ptr := 0xa3f2429e47630d21

def payload (key : Key) (pos record : Raw) (prior : Ptr) :=
  encode 8 tag.toNat ++ [7] ++ field record 42 32 ++ asBytes key ++
    field pos 53 4 ++ field pos 129 8 ++ encode 8 prior.toNat ++ field pos 149 8 ++
    field record 108 8

def body (b ctx p r prior : Ptr) : SolanaM Unit := do
  let e := b+16
  memcpy (e+9) (r+42) 32
  (do memcpy (e+41) (← loadU64 ctx 16) 32)
  memcpy (e+73) (p+53) 4
  (do storeU64 e 77 (← loadU64 p 129))
  storeU64 e 85 prior
  (do storeU64 e 93 (← loadU64 p 149))
  (do storeU64 e 101 (← loadU64 r 108))
  sysLogData b 1

theorem parts (ctx p r prior : Ptr) :
    LaneCashPool.fraction ctx p r prior = (do
      let b ← header 128 109 tag
      body b ctx p r prior : SolanaM Unit) := by
  simp only [LaneCashPool.fraction,header,Owner.seed,body,tag,UInt64.zero_add,
    GovernRole.assoc,CreateInvoke.pureBind]

structure Inputs (s : SvmState) (ctx p r : Ptr) (k : Key) (pos record : Raw) : Prop where
  room : 128 ≤ s.stackSp.toNat
  key : LaneCashEventKey.KeySource s ctx k
  position : Source s p pos.data
  execution : Source s r record.data
  ps : pos.data.length = 157
  rs : record.data.length = 124

variable {k : Key}
theorem run (h : Inputs s ctx p r k pos record) (prior : Ptr) :
    ∃ t, LaneCashPool.fraction ctx p r prior s = .ok () t ∧
      GovernEmit.Emits s t (payload k pos record prior) := by
  have ps := h.ps
  have rs := h.rs
  let b := s.stackSp-128
  obtain ⟨s0,start,b0⟩ := startHeader s 128 109 tag (by decide) (by decide) h.room
  obtain ⟨s1,op1,b1⟩ := b0.field h.execution 42 32 (by omega)
  obtain ⟨s2,op2,b2⟩ := LaneCashEventKey.copy h.key b1
  obtain ⟨s3,op3,b3⟩ := b2.field h.position 53 4 (by omega)
  obtain ⟨s4,op4,b4⟩ := b3.word h.position 129 (by omega)
  obtain ⟨s5,op5,b5⟩ := putWord b4 prior
  obtain ⟨s6,op6,b6⟩ := b5.word h.position 149 (by omega)
  obtain ⟨s7,op7,b7⟩ := b6.word h.execution 108 (by omega)
  have final : Prefix 128 s s7 b (descriptor b 109 ++ payload k pos record prior) 109 := by
    simp only [payload,field,List.append_assoc]
    simp only [headerBytes,List.append_assoc] at b7
    exact b7
  have len := final.length
  rw [List.length_append,show (descriptor b 109).length = 16 by simp [descriptor,width]] at len
  have last := finishAt 109 (by decide) final.frame (by change _ = 109;omega)
  refine ⟨_,?_,OwnerEmit.loggedTrace _ final.frame.trace,final.frame.keeps⟩
  rw [parts,CollectSequence.bind start]
  unfold body
  refine (bind_ok_iff ..).mpr ⟨(),_,op1,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op2,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op3,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op4,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op5,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op6,?_⟩
  exact (bind_ok_iff ..).mpr ⟨(),_,op7,last⟩

theorem host (domain : field record 42 32 = asBytes a.domain.account.key)
    (market : field pos 53 4 = LaneCashWire.market a)
    (seq : field pos 129 8 = field a.position 129 8)
    (old : encode 8 prior.toNat = field a.position 149 8)
    (next : field pos 149 8 = encode 8 plan.after.fraction)
    (revision : field record 108 8 = encode 8 (LaneCashEvents.revision a)) :
    payload a.position.account.key pos record prior = LaneCashEvents.fraction a plan := by
  rw [payload,domain,market,seq,old,next,revision]
  rfl

theorem stable (b ctx p r prior : Ptr) : CollectLogLevel.Stable (body b ctx p r prior) := by
  unfold body
  refine CollectLogLevel.bind (CollectLogLevel.copy _ _ _) ?_
  intro _
  refine CollectLogLevel.bind (LaneCashEventKey.level _ _ _) ?_
  intro _
  refine CollectLogLevel.bind (CollectLogLevel.copy _ _ _) ?_
  intro _
  refine CollectLogLevel.bind (LaneCashEventKey.word _ _ _ _) ?_
  intro _
  refine CollectLogLevel.bind (by intro s x t h;cases h;rfl) ?_
  intro _
  refine CollectLogLevel.bind (LaneCashEventKey.word _ _ _ _) ?_
  intro _
  refine CollectLogLevel.bind (LaneCashEventKey.word _ _ _ _) ?_
  intro _ s x t h
  cases h
  rfl

theorem depth (op : LaneCashPool.fraction ctx p r prior s = .ok () t) :
    t.stackSp = s.stackSp-128 := by
  rw [parts,bind_ok_iff] at op
  obtain ⟨b,u,start,finish⟩ := op
  apply (stable _ _ _ _ _ _ _ _ finish).trans
  cases start
  rfl

end Program.LaneCashFraction
