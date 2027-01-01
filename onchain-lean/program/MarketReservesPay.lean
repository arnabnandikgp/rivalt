import MarketReservesRule
import MarketReserves
import PrefundStage

namespace Program.MarketReservesPay
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open MarketReservesRule (price vacant)
open MarketReserves (pay)
open OrderRule (Row)
open CreateBank (funds cost)
open BankSetupMap (Call)
variable {s v t : SvmState} {g d sys owner space buf : Ptr} {rt : StartRule.Runtime}
    {a r y : Row} {id : Key}

/-- The runtime contract only concerns the actual System calls and
input image at the selected bump. The creating program and installed
account owner are independent for the classic token destination. -/
structure Bank (s v : SvmState) (g d sys owner space buf : Ptr) (rt : StartRule.Runtime)
    (a r y : Row) (id : Key) : Prop where
  linked : CreateFresh.Linked v g d sys a.raw r.raw y.raw r.funds
  rate : v.rent.lamportsPerByteYear.toNat = rt.rate
  privilege : ∀ w data amount, CreateInvoke.Prepared v w g d sys owner space data amount →
    ∀ t, sysInvokeSignedC data (data+72) 2 (buf+96) 1 w = .ok 0 t → r.raw.account.writable = true
  create : r.funds = 0 → vacant r →
    CreateBank.Bank v g d sys owner space buf a.raw.account.key id (funds s g)
  frame : ∀ t, r.funds = 0 → Create.invoke g d sys owner space buf v = .ok () t → Call s t g d space
  prefund : r.funds ≠ 0 →
    PrefundBank.Bank s v g d sys owner space buf r.funds a.raw.account.key id r.raw

def Allocated (s t : SvmState) (g d owner space : Ptr) (rt : StartRule.Runtime)
    (a r : Row) (id : Key) :=
  PrefundBank.Allocated t g d owner space a.raw.account.key id (funds s g)
    (price rt r space.toNat) r.funds.toNat ∧ Call s t g d space

abbrev Valid (a y : Row) :=
  a.raw.signer = true ∧ a.raw.account.writable = true ∧
    y.raw.account.key = 0 ∧ y.raw.executable = true

variable (bank : Bank s v g d sys owner space buf rt a r y id) (ok : Valid a y)
include bank

theorem costEq : cost v space = (space.toNat + 128) * rt.rate := by
  change 128*v.rent.lamportsPerByteYear.toNat + v.rent.lamportsPerByteYear.toNat*space.toNat = _
  rw [bank.rate,Nat.add_mul,Nat.mul_comm rt.rate,Nat.add_comm]

include ok

theorem fresh (zero : r.funds = 0) :
    ProducerEnroll.fresh d sys v = .ok () v ∧ r.raw.account.writable = true ↔ vacant r := by
  rw [← ProducerOpen.checked bank.linked ok.1 ok.2.1,CreateFresh.fresh bank.linked]
  simp [CreateFresh.Ready,Creation.payer,ok.1,ok.2.1,ok.2.2.1,ok.2.2.2,zero,vacant]

theorem applied (step : pay g d sys owner space buf r.funds v = .ok () t) :
    (vacant r ∧ price rt r space.toNat ≤ funds s g) ∧ Allocated s t g d owner space rt a r id := by
  rw [pay] at step
  split at step
  · next h =>
    have zero := beq_iff_eq.mp h
    obtain ⟨_,w,pre,invoke⟩ := (bind_ok_iff ..).mp step
    obtain rfl := ProducerOpen.stationary pre
    have write : r.raw.account.writable = true := by
      obtain ⟨⟨amount,x,data,prepared,syscall⟩,_⟩ := (CreateInvoke.issued ..).mp invoke
      exact bank.privilege x data amount prepared _ syscall
    have empty := (fresh bank ok zero).mp ⟨pre,write⟩
    obtain ⟨enough,out⟩ := CreateBank.created (bank.create zero empty) invoke
    rw [costEq bank] at enough out
    refine ⟨⟨empty,?_⟩,?_,bank.frame _ zero invoke⟩
    · rw [price,zero,UInt64.toNat_zero,Nat.sub_zero]
      exact enough
    · rw [PrefundBank.Allocated,price,zero,UInt64.toNat_zero,Nat.sub_zero,Nat.add_zero,Nat.add_zero]
      exact out
  · next h =>
    obtain ⟨⟨w,empty,enough⟩,out,call⟩ :=
      PrefundBank.created (bank.prefund (beq_eq_false_iff_ne.mp (Bool.eq_false_iff.mpr h))) step
    rw [costEq bank] at enough out
    exact ⟨⟨⟨w,empty⟩,enough⟩,out,call⟩

theorem allowed :
    (∃ t, pay g d sys owner space buf r.funds v = .ok () t) ↔
      vacant r ∧ price rt r space.toNat ≤ funds s g := by
  constructor
  · rintro ⟨_,step⟩
    exact (applied bank ok step).1
  · rintro ⟨empty,enough⟩
    by_cases h : r.funds = 0
    · obtain ⟨t,step⟩ := (CreateBank.funded (bank.create h empty)).mpr
        (by rw [costEq bank];simpa only [price,h,UInt64.toNat_zero,Nat.sub_zero] using enough)
      refine ⟨t,?_⟩
      rw [pay,ite_eq_left (beq_iff_eq.mpr h),CollectSequence.bind ((fresh bank ok h).mpr empty).1]
      exact step
    · simp only [pay,beq_eq_false_iff_ne.mpr h,Bool.false_eq_true,ite_false]
      exact (PrefundBank.funded (bank.prefund h)).mpr
        ⟨empty.1,empty.2,by rw [costEq bank];exact enough⟩

end Program.MarketReservesPay
