import StartPayment
import BankCreateExtra

namespace Program.StartLate
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open StartRule (marginSeeds live allowed)
open AccountView (keyPtr dataPtr)
open CollectSequence (bind refused)
open GovernInput (keyAfter below)
open MakerClock (stamp)
open OwnerScratch (keepInput)
open GovernProof (Success)
variable {s t u : SvmState} {x m y pid clk n ix : Ptr} {a b d : Row} {rt : StartRule.Runtime}
    {k : Key} {bump : UInt8} {z h : Ptr} {v w : SvmState} {count height : Ptr}

def check (x m pid height : Ptr) : SolanaM Unit := do
  OrderStart.marginKey m pid
  OrderStart.current (dataPtr m)
  SolanaM.require (height == 1) 6025
  OrderStart.grant (keyPtr x) (dataPtr m)
  SolanaM.require ((← loadU8 (dataPtr m) 78) == 1) 6006

def finish (x m y z pid ix count height : Ptr) (bump : UInt8) : SolanaM Unit := do
  OrderStart.marginKey m pid
  OrderStart.current (dataPtr m)
  if count == 4 then
    SolanaM.require (height == 1) 6025
    OrderStart.grant (keyPtr x) (dataPtr m)
    SolanaM.require ((← loadU8 (dataPtr m) 78) == 1) 6006
    OrderStart.write m y ix bump
  else
    SolanaM.require (count <= 255) 6000
    CreateWire.extra z (count-4).toUInt8.toUInt64 2 0 0

theorem gate : finish x m y z pid ix count height bump s = .ok () t ↔
    count = 4 ∧ ∃ u, check x m pid height s = .ok () u ∧
      OrderStart.write m y ix bump u = .ok () t := by
  by_cases n : count = 4
  · simp only [finish,beq_iff_eq,ite_eq_left n,and_iff_right n]
    simp only [check,bind_ok_iff,OwnerContext.one]
    constructor
    · rintro ⟨u,addr,v,c,w,h,r,g,j,a,l,k,d,last⟩
      exact ⟨k,⟨u,addr,v,c,w,h,r,g,j,a,l,d⟩,last⟩
    · rintro ⟨k,⟨u,addr,v,c,w,h,r,g,j,a,l,d⟩,last⟩
      exact ⟨u,addr,v,c,w,h,r,g,j,a,l,k,d,last⟩
  · simp only [finish,beq_iff_eq,ite_eq_right n]
    simp only [n,bind_ok_iff,BankCreateExtra.scan,and_false,
      exists_false,false_and]

theorem current (bytes : BytesAt s m b.raw.data) (wide : 83 ≤ b.raw.data.length) :
    OrderStart.current m s = .ok () t ↔ live b.raw ∧ t = s := by
  have read (i : Nat) (enough : i+1 ≤ b.raw.data.length) :
      loadU8 m (UInt64.ofNat i) s = .ok (byte b.raw i) s :=
    (loadU8_ok_iff ..).mpr ⟨(AccountImage.asByte bytes i enough).symm,rfl⟩
  have a : loadU8 m 8 s = .ok (byte b.raw 8) s := read 8 (by omega)
  have c : loadU8 m 82 s = .ok (byte b.raw 82) s := read 82 wide
  have d : loadU8 m 79 s = .ok (byte b.raw 79) s := read 79 (by omega)
  rw [OrderStart.current,bind a,bind c,bind d]
  simp only [require_ok_iff,live,Bool.and_eq_true,beq_iff_eq,and_assoc]

structure Context (s : SvmState) (x m pid : Ptr) (rt : StartRule.Runtime) (a b : Row) : Prop where
  payer : Address.Stored s (keyPtr x) a.raw.account.key
  margin : Address.Stored s (keyPtr m) b.raw.account.key
  data : BytesAt s (dataPtr m) b.raw.data
  high : s.stackSp.toNat ≤ (dataPtr m).toNat
  size : 150 ≤ b.raw.data.length
  clock : StartGrant.Clock s rt.now
  room : 145 ≤ s.stackSp.toNat
  derive : RegisterLookup.userResult s m pid = rt.env.derive (marginSeeds b.raw)

abbrev Conditions (rt : StartRule.Runtime) (a b : Row) :=
  rt.env.derive (marginSeeds b.raw) = some b.raw.account.key ∧ live b.raw ∧
    rt.env.height = 1 ∧ allowed a.raw.account.key b.raw rt.now ∧ byte b.raw 78 = 1

theorem access (q : Context s x m pid rt a b) :
    GovernCheck.Spec s (check x m pid rt.env.height s) 144 (Conditions rt a b) := by
  have room := q.room
  have size := q.size
  have one := StartSeeds.recordAddress (pid := pid) q.margin (by omega)
  rw [q.derive] at one
  unfold check Conditions
  refine GovernCheck.combine (b := 40) one ?_
  intro v _ f
  have lev := f.level
  have high := q.high
  have bytes := keepInput q.data high (below f)
  refine GovernCheck.before (fun _ => current bytes (by omega)) ?_
  refine GovernCheck.before (by intro;rw [require_ok_iff,beq_iff_eq]) ?_
  have clk : StartGrant.Clock v rt.now := by
    have al := q.clock.aligned
    have bot := q.clock.below
    exact ⟨by omega,by omega,by omega,by
      rw [show v.unixTimestamp = s.unixTimestamp from congrArg Prod.fst f.trace,q.clock.now]⟩
  have step := StartGrant.grant clk (keyAfter q.payer f) bytes (by omega) q.size
  have g := (StartGrant.read clk).2.1
  have data := keepInput bytes (by omega) (below g)
  have mode : loadU8 (dataPtr m) 78 (stamp v) = .ok (byte b.raw 78) (stamp v) :=
    (loadU8_ok_iff ..).mpr ⟨(AccountImage.asByte data 78 (by omega)).symm,rfl⟩
  by_cases ok : allowed a.raw.account.key b.raw rt.now
  · rw [ite_eq_left ok] at step
    rw [bind step,bind mode,and_iff_right ok]
    constructor
    · simp only [Success,require_ok_iff,beq_iff_eq,exists_eq_right]
    · intro w op
      rw [((require_ok_iff ..).mp op).2]
      exact g
  · rw [ite_eq_right ok] at step
    rw [refused step]
    constructor
    · simp [Success,ok]
    · intro w op;contradiction

end Program.StartLate
