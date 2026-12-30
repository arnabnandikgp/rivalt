import LaneCashClaimBody

namespace Program.LaneCashClaim
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open Governance (asBytes field)
open EventBuffer FundBuffer
open LaneEndEventWord (putWord putByte)
open LaneCashWire (Accounts)
open LaneCashPlan (Plan)
variable {s t u : SvmState} {ctx p r m b key prior rev : Ptr}
    {ma pos record : Raw} {xs ys : Bytes} {cap n : Nat} {a : Accounts} {plan : Plan}

open CollectSequence (bind refused)
variable {k : Key} {seq : Ptr}

def build (ctx m p seq rev : Ptr) : SolanaM Unit := do
  let b ← LaneCashClaimBuffer.beginEvent
  LaneCashClaimStart.body b ctx m p seq
  LaneCashClaimBody.body b ctx p
  LaneCashClaimClose.finish b rev

theorem parts (ctx m p r rev : Ptr) :
    LaneCashPool.claim ctx m p r rev = (do
      let seq ← loadU64 r 108
      SolanaM.require (seq != 0xffffffffffffffff) 6010
      build ctx m p seq rev : SolanaM Unit) := by
  by_cases h : rev = 0 <;>
    simp only [LaneCashPool.claim,build,LaneCashClaimBuffer.beginEvent,LaneCashClaimStart.body,
      LaneCashClaimBody.body,LaneCashClaimClose.finish,ReleaseLogClose.finish,
      LaneCashClaimBuffer.tag,beq_iff_eq,h,ite_true,ite_false,GovernRole.assoc,CreateInvoke.pureBind]

theorem overflow (over : s.readU64 (r+108) = 0xffffffffffffffff) (ctx m p rev : Ptr) :
    LaneCashPool.claim ctx m p r rev s = .err 6010 s := by
  rw [parts,bind (show loadU64 r 108 s = .ok 0xffffffffffffffff s by rw [← over];rfl)]
  rfl

def payload (k : Key) (ma pos : Raw) (plan : Plan) (seq rev : Ptr) :=
  (LaneCashClaimStart.payload k ma pos seq ++ LaneCashClaimBody.payload pos plan) ++
    LaneCashClaimClose.suffix rev

theorem run (h : LaneCashClaimStart.Inputs s ctx m p k ma pos)
    (w : LaneCashClaimBody.Inputs s ctx p pos plan)
    (get : s.readU64 (r+108) = seq) (ok : seq ≠ 0xffffffffffffffff) (rev : Ptr) :
    ∃ t, LaneCashPool.claim ctx m p r rev s = .ok () t ∧
      GovernEmit.Emits s t (payload k ma pos plan seq rev) ∧ t.stackSp = s.stackSp-296 := by
  obtain ⟨u,v,op,pre⟩ := LaneCashClaimBuffer.start h.room
  obtain ⟨x,one,first⟩ := LaneCashClaimStart.run h pre seq
  obtain ⟨y,two,second⟩ := LaneCashClaimBody.run w first
  obtain ⟨t,three,logged,level⟩ := LaneCashClaimClose.run second rev
  have check : SolanaM.require (seq != 0xffffffffffffffff) 6010 s = .ok () s := by
    simp only [bne_iff_ne.mpr ok];rfl
  refine ⟨t,?_,logged,?_⟩
  · rw [parts,bind (show loadU64 r 108 s = .ok seq s by rw [← get];rfl),bind check,
      build,bind op,bind one,bind two]
    exact three
  · have depth : u.stackSp = s.stackSp-296 := by cases op;rfl
    exact level.trans ((LaneCashClaimBody.stable _ _ _ _ _ _ two).trans
      ((LaneCashClaimStart.stable _ _ _ _ _ _ _ _ one).trans depth))

def Posted (p : Plan) (rev : Ptr) :=
  match p.paid with
  | none => rev = 0
  | some pair => rev ≠ 0 ∧ rev.toNat = pair.allocation.sequence

theorem tail (h : Posted plan rev) :
    LaneCashClaimClose.suffix rev = match plan.paid with
    | none => [0]
    | some pair => [1] ++ encode 8 pair.allocation.sequence := by
  unfold Posted at h
  cases eq : plan.paid with
  | none =>
    rw [eq] at h
    simp [LaneCashClaimClose.suffix,show rev = 0 from h]
  | some pair =>
    rw [eq] at h
    obtain ⟨pos,amount⟩ := h
    simp [LaneCashClaimClose.suffix,pos,amount]

theorem host (domain : field ma 10 32 = asBytes a.domain.account.key)
    (owner : field ma 42 32 = asBytes a.owner.account.key)
    (market : field pos 53 4 = LaneCashWire.market a)
    (revision : (seq+1).toNat = LaneCashEvents.revision a)
    (serial : field pos 129 8 = field a.position 129 8)
    (lots : field pos 57 8 = field a.position 57 8)
    (basis : field pos 65 16 = Cross.enc 16 plan.position.basis)
    (cash : field pos 45 8 = encode 8 plan.after.cash)
    (payment : Posted plan rev) :
    payload a.position.account.key ma pos plan seq rev = LaneCashEvents.claim a plan := by
  rw [payload,LaneCashClaimStart.payload,LaneCashClaimBody.payload,domain,owner,market,
    revision,serial,lots,basis,cash,tail payment]
  simp only [LaneCashEvents.claim,LaneCashClaimBody.rates,LaneCashClaimBody.values,
    LaneCashClaimBody.amounts,List.append_assoc]
  rfl

end Program.LaneCashClaim
