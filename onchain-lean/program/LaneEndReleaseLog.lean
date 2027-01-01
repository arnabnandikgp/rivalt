import LaneEndReleaseEvent

namespace Program.LaneEndReleaseLog
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open CashAccounts Governance EventBuffer FundBuffer
variable {b r m p : Ptr} {xs ys : Bytes} {cap n : Nat}

open LaneEndEventWord
variable {row : Raw} {f prior atoms : Ptr}

open LaneEndReleaseEvent

structure Inputs (s : SvmState) (m p r : Ptr) (ma pos row : Raw) : Prop where
  margin : Source s (AccountView.dataPtr m) ma.data
  marginKey : Source s (AccountView.keyPtr m) (asBytes ma.account.key)
  posKey : Source s (AccountView.keyPtr p) (asBytes pos.account.key)
  residual : Source s r row.data
  ms : ma.data.length = 1698
  rs : row.data.length = 100
  room : 216 ≤ s.stackSp.toNat

theorem run (h : Inputs s m p r ma pos row) (f prior atoms : Ptr) :
    ∃ t, LaneEndPay.logRelease m p r f prior atoms s = .ok () t ∧
      GovernEmit.Emits s t (payload ma pos row f prior atoms) := by
  have ms := h.ms
  have rs := h.rs
  let b := s.stackSp-216
  obtain ⟨s0,first,b0⟩ := startHeader s 216 193 tag (by decide) (by decide) h.room
  obtain ⟨s1,op1,b1⟩ := b0.field h.margin 10 32 (by omega)
  obtain ⟨s2,op2,b2⟩ := b1.copy h.posKey 32 (width ..)
  obtain ⟨s3,op3,b3⟩ := b2.copy h.marginKey 32 (width ..)
  obtain ⟨s4,op4,b4⟩ := b3.field h.margin 42 32 (by omega)
  obtain ⟨s5,op5,b5⟩ := putWord b4 f
  obtain ⟨s6,op6,b6⟩ := putWord b5 prior
  obtain ⟨s7,op7,b7⟩ := putWord b6 0
  obtain ⟨s8,op8,b8⟩ := b7.word h.residual 76 (by omega)
  obtain ⟨s9,op9,b9⟩ := putWord b8 0
  obtain ⟨s10,op10,b10⟩ := putWord b9 atoms
  obtain ⟨s11,op11,b11⟩ := b10.word h.residual 92 (by omega)
  have final : Prefix 216 s s11 b (descriptor b 193 ++ payload ma pos row f prior atoms) 193 := by
    simp only [payload,field,List.append_assoc]
    simp only [headerBytes,List.append_assoc,UInt64.toNat_zero] at b11
    exact b11
  have len := final.length
  rw [List.length_append,show (descriptor b 193).length = 16 by simp [descriptor,width]] at len
  have last := finishAt 193 (by decide) final.frame (by change _ = 193;omega)
  refine ⟨_,?_,OwnerEmit.loggedTrace _ final.frame.trace,final.frame.keeps⟩
  rw [parts]
  refine (bind_ok_iff ..).mpr ⟨_,_,first,?_⟩
  unfold body
  refine (bind_ok_iff ..).mpr ⟨(),_,op1,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op2,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op3,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op4,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op5,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op6,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op7,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op8,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op9,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op10,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op11,?_⟩
  exact last

theorem stable (b m p r f prior atoms : Ptr) : CollectLogLevel.Stable (body b m p r f prior atoms) := by
  unfold body
  simp only [GovernRole.assoc]
  refine CollectLogLevel.bind (CollectLogLevel.copy _ _ _) ?_
  intro _
  refine CollectLogLevel.bind (CollectLogLevel.copy _ _ _) ?_
  intro _
  refine CollectLogLevel.bind (CollectLogLevel.copy _ _ _) ?_
  intro _
  refine CollectLogLevel.bind (CollectLogLevel.copy _ _ _) ?_
  intro _
  refine CollectLogLevel.bind (by intro s x t h;cases h;rfl) ?_
  intro _
  refine CollectLogLevel.bind (by intro s x t h;cases h;rfl) ?_
  intro _
  refine CollectLogLevel.bind (by intro s x t h;cases h;rfl) ?_
  intro _
  refine CollectLogLevel.bind (by intro s x t h;cases h;rfl) ?_
  intro _
  refine CollectLogLevel.bind (by intro s x t h;cases h;rfl) ?_
  intro _
  refine CollectLogLevel.bind (by intro s x t h;cases h;rfl) ?_
  intro _
  refine CollectLogLevel.bind (by intro s x t h;cases h;rfl) ?_
  intro _
  refine CollectLogLevel.bind (by intro s x t h;cases h;rfl) ?_
  intro _
  refine CollectLogLevel.bind (by intro s x t h;cases h;rfl) ?_
  intro _
  intro s x t h
  cases h
  rfl

theorem depth (ok : LaneEndPay.logRelease m p r f prior atoms s = .ok () t) :
    t.stackSp = s.stackSp-216 := by
  rw [parts,bind_ok_iff] at ok
  obtain ⟨b,u,begin,finish⟩ := ok
  rw [stable _ _ _ _ _ _ _ _ _ _ finish]
  simp only [header,Owner.seed,Bind.bind,SolanaM.bind,stackAlloc,rawStackAlloc,
    storeU64,rawStoreU64,storeU8,rawStoreU8,Pure.pure,SolanaM.pure] at begin
  cases begin
  rfl

end Program.LaneEndReleaseLog
