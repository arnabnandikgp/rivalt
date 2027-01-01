import PrefundFeePlan
import PrefundStage
import FeeOpenService

namespace Program.PrefundFeePayment
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open FeeOpenRule (selected header seeds cost distinct)
open FeeOpenSeeds (args prepare)
open PrefundFeeRule (proposed eligible charge unused system called)
open PrefundFee (allocate provision)
open CollectSequence (bind)
variable {s t : SvmState} {x m y pid ix : Ptr} {a b d sys : Row} {rt : StartRule.Runtime}
    {msg : Bytes} {bump : UInt8} {env : Governance.Env} {z : Ptr}

structure Contract (s : SvmState) (x m y z pid ix : Ptr) (env : Governance.Env)
    (rt : StartRule.Runtime) (msg : Bytes) (a b d sys : Row) : Prop where
  first : d.funds = 0 → FeeOpenPayment.Contract s x m y z pid ix env rt msg a b d sys
  stage : d.funds ≠ 0 → system sys →
    PrefundStage.Context s (args s m ix) x y z pid 3 59 (prepare m ix)
      env a.raw d.raw sys.raw d.funds (seeds b.raw msg)
  link : CreateFresh.Linked s x y z a.raw d.raw sys.raw d.funds
  find : rt.find = env.derive
  program : env.runtime.clearing = rt.env.program
  balance : CreateBank.funds s x = a.funds.toNat
  rate : rt.rate = s.rent.lamportsPerByteYear.toNat
  signed : selected msg
  different : distinct a b d sys
  head : header rt a b

def Tried (s : SvmState) (x m y z pid ix : Ptr) (d : Row) :=
  if d.funds = 0 then ProducerStage.Tried s (args s m ix) x y z pid 3 59 d.raw
  else PrefundFee.system z s = .ok () s ∧
    PrefundStage.Tried s (args s m ix) x y z pid 3 59 d.funds d.raw

theorem fresh (zero : d.funds = 0) :
    proposed rt msg a b d sys = some bump ↔ FeeOpenRule.proposed rt msg a b d sys = some bump := by
  rw [PrefundFeePlan.proposedIff,FeeOpenPlan.proposedIff,eligible,ite_eq_left zero]

variable (q : Contract s x m y z pid ix env rt msg a b d sys)
include q

theorem price : CreateBank.cost s 59 = cost rt := by
  change 128*s.rent.lamportsPerByteYear.toNat + s.rent.lamportsPerByteYear.toNat*59 = 187*rt.rate
  rw [q.rate];omega

theorem checked : PrefundFee.system z s = .ok () t ↔ system sys ∧ t = s := by
  have addr := q.link.program.address.bytes.data
  have eq : PrefundFee.system z s = .ok () t ↔
      (do CPI.checkSystemProg z;Owner.check (← AccountView.isExecutable z) : SolanaM Unit) s =
        .ok () t := by
    simp only [PrefundFee.system,CPI.checkSystemProg,GovernRole.assoc,
      bind_ok_iff,OwnerContext.one,require_ok_iff]
  rw [eq,bind_ok_iff,OwnerContext.one]
  simp [CreateFresh.system addr,AccountView.isExecutable,Owner.check,bind_ok_iff,require_ok_iff,
    system,and_assoc]
  intro _ _
  exact q.link.executable

theorem zero (h : d.funds = 0) :
    allocate x m y z pid ix s = FeeOpen.allocate x m y z pid ix s := by
  have val : AccountView.lamports y s = .ok d.funds s := by
    rw [← q.link.funds];rfl
  rw [allocate,bind val,h]
  rfl

theorem positive (h : d.funds ≠ 0) :
    allocate x m y z pid ix s = .ok bump t ↔ system sys ∧
      PrefundStage.pay x y z pid 3 59 d.funds (prepare m ix) s = .ok bump t := by
  have val : AccountView.lamports y s = .ok d.funds s := by
    rw [← q.link.funds];rfl
  rw [allocate,bind val,beq_eq_false_iff_ne.mpr h]
  change (do PrefundFee.system z;provision x m y z pid ix d.funds : SolanaM UInt8) s = .ok bump t ↔ _
  rw [bind_ok_iff,OwnerContext.one]
  simp only [checked q]
  constructor
  · rintro ⟨_,⟨good,rfl⟩,op⟩
    exact ⟨good,op⟩
  · rintro ⟨good,op⟩
    exact ⟨s,⟨good,rfl⟩,op⟩

theorem proposal (h : d.funds ≠ 0) :
    proposed rt msg a b d sys = some bump ↔
      system sys ∧ PrefundStage.Asked env d.raw (seeds b.raw msg) bump := by
  rw [PrefundFeePlan.proposedIff,and_iff_right q.signed,and_iff_right q.different,
    and_iff_right q.head,eligible,ite_eq_right h,q.find,PrefundStage.Asked]
  exact ⟨fun ⟨⟨w,sys⟩,ok⟩ => ⟨sys,w,ok⟩,fun ⟨sys,w,ok⟩ => ⟨⟨w,sys⟩,ok⟩⟩

theorem reached (rest : List Row) :
    Tried s x m y z pid ix d ↔ called rt msg (a::b::d::sys::rest) = true := by
  rw [Tried,called,Option.isSome_iff_exists]
  split
  · rename_i h
    rw [FeeOpenPayment.reached (q.first h) rest,FeeOpenRule.called,Option.isSome_iff_exists]
    exact exists_congr (fun _ => (fresh h).symm)
  · rename_i h
    rw [checked q,and_iff_left rfl]
    constructor
    · rintro ⟨good,tried⟩
      obtain ⟨k,asked⟩ := (PrefundStage.reached (q.stage h good)).mp tried
      exact ⟨k,(proposal q h).mpr ⟨good,asked⟩⟩
    · rintro ⟨k,req⟩
      obtain ⟨good,asked⟩ := (proposal q h).mp req
      exact ⟨good,(PrefundStage.reached (q.stage h good)).mpr ⟨k,asked⟩⟩

theorem funded : (∃ t, allocate x m y z pid ix s = .ok bump t) ↔
    proposed rt msg a b d sys = some bump ∧ unused d ∧ charge rt d ≤ a.funds.toNat := by
  by_cases h : d.funds = 0
  · simp only [zero q h]
    rw [FeeOpenPayment.funded (q.first h),fresh h,charge,h,UInt64.toNat_zero,Nat.sub_zero]
    constructor
    · rintro ⟨req,paid⟩
      obtain ⟨_,_,_,⟨_,owner,data,exec,_⟩,_⟩ := FeeOpenPlan.proposedIff.mp req
      exact ⟨req,⟨owner,data,exec⟩,paid⟩
    · exact fun ⟨req,_,paid⟩ => ⟨req,paid⟩
  · rw [proposal q h,charge,← price q,← q.balance]
    constructor
    · rintro ⟨t,ok⟩
      obtain ⟨good,step⟩ := (positive q h).mp ok
      obtain ⟨asked,empty,enough⟩ := (PrefundStage.allocated (q.stage h good) step).1
      exact ⟨⟨good,asked⟩,empty,enough⟩
    · rintro ⟨⟨good,asked⟩,empty,enough⟩
      obtain ⟨t,ok⟩ := (PrefundStage.admissible (q.stage h good)).mpr ⟨asked,empty,enough⟩
      exact ⟨t,(positive q h).mpr ⟨good,ok⟩⟩

theorem transferred (ok : allocate x m y z pid ix s = .ok bump t) :
    PrefundBank.Allocated t x y pid 59 a.raw.account.key rt.env.program
      a.funds.toNat (charge rt d) d.funds.toNat := by
  by_cases h : d.funds = 0
  · rw [zero q h] at ok
    rw [PrefundBank.Allocated,charge,h,UInt64.toNat_zero,Nat.sub_zero,Nat.add_zero,Nat.add_zero]
    exact FeeOpenPayment.transferred (q.first h) ok
  · obtain ⟨good,step⟩ := (positive q h).mp ok
    rw [← q.program,← q.balance,charge,← price q]
    exact (PrefundStage.allocated (q.stage h good) step).2.1

end Program.PrefundFeePayment
