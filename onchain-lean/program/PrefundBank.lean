import PrefundCalls

namespace Program.PrefundBank
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open AccountImage (KeyAt keyEq)
open CreateBank (cost funds)
open BankSetupMap (Call)
open PrefundCalls (Transfer Allocate Assign Paid Issued TopUp)
variable {s start t u v : SvmState} {g d y pid space seeds current required : Ptr}
    {payer program : Key} {dst : Raw}

/-- Reuse the allocation postcondition with total initial funds
and final destination balance. The debit cancels the prior balance. -/
abbrev Allocated (t : SvmState) (g d pid space : Ptr) (payer program : Key)
    (cash fee prior : Nat) :=
  CreateBank.Allocated t g d pid space payer program (cash + prior) (fee + prior)

def Ready (dst : Raw) :=
  dst.account.program = 0 ∧ dst.data = [] ∧ dst.executable = false

/-- Local System contract for an ordinary payer. A top-up may succeed
even if allocation later fails on a previously occupied destination.
The runtime supplies effects only for the actual ordered calls. -/
structure Bank (s start : SvmState) (g d y pid space seeds current : Ptr)
    (payer program : Key) (dst : Raw) : Prop where
  layout : CreateRent.Layout start
  supported : CreateRent.Supported start.rent space
  transfer : ∀ required r, Create.rent space start = .ok required r → current < required →
    ((∃ t, Transfer r t g d y (required-current)) ↔
      dst.account.writable = true ∧ (required-current).toNat ≤ funds s g)
  allocate : ∀ required u, Paid start u g d y space current required →
    ((∃ v, Allocate u v d y space seeds) ↔ dst.account.writable = true ∧ Ready dst)
  assign : ∀ required u v, Paid start u g d y space current required →
    Allocate u v d y space seeds → ∃ t, Assign v t d y pid seeds
  effects : ∀ required t, Issued start t g d y pid space seeds current required →
    Allocated t g d pid space payer program (funds s g)
      (required.toNat - current.toNat) current.toNat ∧ Call s t g d space

theorem balances {cash fee prior : Nat}
    (a : Allocated t g d pid space payer program cash fee prior) (enough : fee ≤ cash) :
    funds t g = cash - fee ∧ funds t d = fee + prior ∧
      funds t g + funds t d = cash + prior := by
  have debit := a.debit
  have credit := a.credit
  omega

variable (bank : Bank s start g d y pid space seeds current payer program dst)
include bank

theorem price (rent : Create.rent space start = .ok required u) :
    required.toNat = cost start space := by
  have p := CreateRent.payment bank.layout space
  rw [rent] at p
  exact p.2.2.2.1

theorem charge (paid : Paid start u g d y space current required) :
    required.toNat - current.toNat ≤ funds s g := by
  obtain ⟨r,rent,top⟩ := paid
  unfold TopUp at top
  split at top
  · next lt =>
    have enough := ((bank.transfer _ _ rent lt).mp ⟨u,top⟩).2
    rwa [UInt64.toNat_sub_of_le _ _ (UInt64.le_of_lt lt)] at enough
  · next ge =>
    rw [UInt64.lt_iff_toNat_lt] at ge
    omega

theorem created (ok : Prefund.invoke g d y pid space seeds current start = .ok () t) :
    (dst.account.writable = true ∧ Ready dst ∧ cost start space - current.toNat ≤ funds s g) ∧
    Allocated t g d pid space payer program (funds s g)
      (cost start space - current.toNat) current.toNat ∧ Call s t g d space := by
  obtain ⟨⟨req,issued⟩,_⟩ := PrefundCalls.issued.mp ok
  have effects := bank.effects _ _ issued
  obtain ⟨u,v,paid,alloc,_⟩ := issued
  have due := charge bank paid
  obtain ⟨writable,empty⟩ := (bank.allocate _ _ paid).mp ⟨v,alloc⟩
  obtain ⟨r,rent,_⟩ := paid
  rw [← price bank rent]
  exact ⟨⟨writable,empty,due⟩,effects⟩

theorem paid (writable : dst.account.writable = true)
    (enough : cost start space - current.toNat ≤ funds s g) :
    ∃ required u, Paid start u g d y space current required := by
  have p := CreateRent.payment bank.layout space
  cases rent : Create.rent space start with
  | err code t =>
    rw [rent] at p
    exact (p.1 bank.supported).elim
  | ok req r =>
    by_cases lt : current < req
    · have eq := price bank rent
      obtain ⟨u,op⟩ := (bank.transfer _ _ rent lt).mpr
        ⟨writable,by rw [UInt64.toNat_sub_of_le _ _ (UInt64.le_of_lt lt),eq];exact enough⟩
      exact ⟨req,u,r,rent,by rw [TopUp,ite_eq_left lt];exact op⟩
    · exact ⟨req,r,r,rent,by rw [TopUp,ite_eq_right lt]⟩

theorem funded : (∃ t, Prefund.invoke g d y pid space seeds current start = .ok () t) ↔
    dst.account.writable = true ∧ Ready dst ∧ cost start space - current.toNat ≤ funds s g := by
  constructor
  · rintro ⟨t,ok⟩
    exact (created bank ok).1
  · rintro ⟨writable,empty,enough⟩
    obtain ⟨req,u,top⟩ := paid bank writable enough
    obtain ⟨v,alloc⟩ := (bank.allocate _ _ top).mpr ⟨writable,empty⟩
    obtain ⟨t,last⟩ := bank.assign _ _ _ top alloc
    have calls : Issued start t g d y pid space seeds current req := ⟨u,v,top,alloc,last⟩
    have a := (bank.effects _ _ calls).1
    have own : KeyAt t (AccountView.ownerPtr d) program := a.owner.bytes.data
    have id : KeyAt t pid program := a.id.bytes.data
    exact ⟨t,PrefundCalls.issued.mpr ⟨⟨req,calls⟩,a.length,(keyEq own id).mpr rfl⟩⟩

end Program.PrefundBank
