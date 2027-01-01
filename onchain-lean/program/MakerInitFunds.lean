import MakerInitOpen
import MakerInitPlan

namespace Program.MakerInitFunds
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerInitRule GovernInput
variable {s t u w : SvmState} {owner book price ix buf : Ptr} {rt : MakerInitRule.Runtime}
    {who b a : Raw} {msg : Bytes} {bb pb : UInt8}

open BankSetupSearch (base Scratch)
open CreateSingle (Opened Mapping Permitted)
open CreateBank (Allocated cost funds)
variable {pid sys dst count space : Ptr} {system : Raw} {seeds : List Bytes}
    {e : Governance.Env} {args post v : SvmState} {bump : UInt8}

open MakerInitSeeds (bookArgs priceArgs bookFrame priceFrame)
open MakerInitOpen (First Second)
open MakerInitPlan (total submitted)
open BankSetupMap (Service Call)

/-- The generic System contract calls the selected program field
`clearing`. Here that field is the maker program receiving the accounts. -/
def runtime (s : SvmState) (e : Governance.Env) : MakerInitRule.Runtime :=
  ⟨e.runtime.clearing,e.derive,s.slot.toNat,s.rent.lamportsPerByteYear.toNat⟩

theorem charge (s : SvmState) (e : Governance.Env) (n : Ptr) :
    cost s n = rent (runtime s e) n.toNat := by
  simp only [cost,Rent.minimum,CreateRent.schedule,rent,runtime,Nat.add_mul]
  rw [Nat.add_comm,Nat.mul_comm n.toNat]

structure Context (s : SvmState) (owner book price sys pid ix : Ptr)
    (e : Governance.Env) (who b a system : Raw) (msg : Bytes) : Prop where
  first : CreateFresh.Linked s owner book sys who b system 0
  room : 160 ≤ s.stackSp.toNat
  lookup : Service s (bookArgs s owner ix) owner book sys pid 3 619 e who b system
    (MakerInitRule.bookSeeds who msg)
  second : ∀ t bb, First s t owner book sys pid ix bb →
    CreateFresh.Linked t owner price sys who a system 0
  nextRoom : ∀ t bb, First s t owner book sys pid ix bb → 160 ≤ t.stackSp.toNat
  nextLookup : ∀ t bb, First s t owner book sys pid ix bb →
    Service t (priceArgs t book) owner price sys pid 2 82 e who a system (MakerInitRule.priceSeeds b)
  schedule : ∀ t bb, First s t owner book sys pid ix bb → t.rent = s.rent

def Permits (s : SvmState) (owner : Ptr) (e : Governance.Env) (who b a system : Raw)
    (msg : Bytes) (bb pb : UInt8) :=
  CreateFresh.Ready who b system 0 ∧ CreateFresh.Ready who a system 0 ∧
  e.derive (MakerInitRule.bookSeeds who msg) = some (b.account.key,bb) ∧
  e.derive (MakerInitRule.priceSeeds b) = some (a.account.key,pb) ∧
  total (runtime s e) ≤ funds s owner

variable (h : Context s owner book price sys pid ix e who b a system msg)
include h

theorem bookMap : Mapping s (bookArgs s owner ix) owner book sys pid (base s)
    3 619 e who b system (MakerInitRule.bookSeeds who msg) :=
  BankSetupMap.mapping (bookFrame h.room owner ix) (by decide) h.first h.lookup

theorem priceMap (one : First s t owner book sys pid ix bb) :
    Mapping t (priceArgs t book) owner price sys pid (base t)
      2 82 e who a system (MakerInitRule.priceSeeds b) :=
  BankSetupMap.mapping (priceFrame (h.nextRoom _ _ one) book) (by decide)
    (h.second _ _ one) (h.nextLookup _ _ one)

theorem priceCost (one : First s t owner book sys pid ix bb) :
    cost t 82 = rent (runtime s e) 82 := by
  rw [charge t e]
  unfold runtime
  simp only [h.schedule _ _ one,rent]
  rfl

theorem paid (one : First s t owner book sys pid ix bb)
    (two : Second t u owner book price sys pid pb) :
    Permits s owner e who b a system msg bb pb ∧
    Allocated t owner book pid 619 who.account.key e.runtime.clearing
      (funds s owner) (rent (runtime s e) 619) ∧
    Allocated u owner price pid 82 who.account.key e.runtime.clearing
      (funds t owner) (rent (runtime s e) 82) ∧
    funds u owner = funds s owner - total (runtime s e) := by
  obtain ⟨⟨rb,ab,first⟩,bookOut⟩ := CreateSingle.allocation (bookMap h) one
  obtain ⟨⟨ra,ap,second⟩,priceOut⟩ := CreateSingle.allocation (priceMap h one) two
  have fee : cost s 619 = rent (runtime s e) 619 := charge s e 619
  rw [fee] at bookOut first
  rw [priceCost h one] at priceOut second
  rw [bookOut.debit] at second
  refine ⟨⟨rb,ra,ab,ap,by unfold total;omega⟩,bookOut,priceOut,?_⟩
  rw [priceOut.debit,bookOut.debit,Nat.sub_sub]

theorem funded (perm : Permits s owner e who b a system msg bb pb) :
    ∃ t u, First s t owner book sys pid ix bb ∧ Second t u owner book price sys pid pb := by
  obtain ⟨rb,ra,ab,ap,budget⟩ := perm
  unfold total at budget
  have fee : cost s 619 = rent (runtime s e) 619 := charge s e 619
  obtain ⟨t,one⟩ := (CreateSingle.admissible (bookMap h)).mpr ⟨rb,ab,by rw [fee];omega⟩
  have debited := (CreateSingle.allocation (bookMap h) one).2.debit
  obtain ⟨u,two⟩ := (CreateSingle.admissible (priceMap h one)).mpr
    ⟨ra,ap,by rw [priceCost h one,debited,fee];omega⟩
  exact ⟨t,u,one,two⟩

end Program.MakerInitFunds
