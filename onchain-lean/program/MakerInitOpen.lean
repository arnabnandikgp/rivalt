import MakerInitSeeds

namespace Program.MakerInitOpen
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

open MakerInitSeeds

def prepBook (owner ix : Ptr) : SolanaM Ptr := do
  let seeds ← stackAlloc 160
  storeU32 seeds 145 0x6b6f6f62
  Owner.seed seeds 0 (seeds+145) 4
  Owner.seed seeds 16 (AccountView.keyPtr owner) 32
  Owner.seed seeds 32 (ix+8) 32
  return seeds

def prepPrice (book : Ptr) : SolanaM Ptr := do
  let seeds ← stackAlloc 160
  storeU64 seeds 145 0x6563697270
  Owner.seed seeds 0 (seeds+145) 5
  Owner.seed seeds 16 (AccountView.keyPtr book) 32
  return seeds

def allocate (owner dst sys pid count space : Ptr) (prep : SolanaM Ptr) : SolanaM UInt8 := do
  Create.fresh owner dst sys
  let seeds ← prep
  let bump ← MakerInit.derive dst pid seeds count
  Create.invoke owner dst sys pid space seeds
  return bump

theorem opened {prep : SolanaM Ptr} (link : CreateFresh.Linked s owner dst sys who a system 0)
    (step : prep s = .ok (base s) args) :
    allocate owner dst sys pid count space prep s = .ok bump t ↔
      Opened s args t owner dst sys pid (base s) count space bump := by
  rw [allocate,bind_ok_iff,OwnerContext.one]
  constructor
  · rintro ⟨w,fresh,body⟩
    have idem := ((CreateFresh.fresh link).mp fresh).2
    subst w
    rw [MakerClock.bind step,bind_ok_iff] at body
    obtain ⟨k,v,found,call⟩ := body
    rw [bind_ok_iff,OwnerContext.one] at call
    obtain ⟨post,op,last⟩ := call
    rw [pure_ok_iff] at last
    obtain ⟨rfl,rfl⟩ := last
    exact ⟨fresh,_,derived.mp found,op⟩
  · rintro ⟨fresh,v,found,call⟩
    refine ⟨s,fresh,?_⟩
    rw [MakerClock.bind step,MakerClock.bind (derived.mpr found),MakerClock.bind call]
    rfl

abbrev First (s t : SvmState) (owner book sys pid ix : Ptr) (bb : UInt8) :=
  Opened s (bookArgs s owner ix) t owner book sys pid (base s) 3 619 bb

abbrev Second (t u : SvmState) (owner book price sys pid : Ptr) (pb : UInt8) :=
  Opened t (priceArgs t book) u owner price sys pid (base t) 2 82 pb

theorem first (link : CreateFresh.Linked s owner book sys who b system 0) :
    MakerInit.newBook owner book sys pid ix s = .ok bb t ↔ First s t owner book sys pid ix bb := by
  have op : MakerInit.newBook owner book sys pid ix =
      allocate owner book sys pid 3 619 (prepBook owner ix) := by
    simp only [MakerInit.newBook,allocate,prepBook,GovernRole.assoc,CreateInvoke.pureBind]
  rw [op]
  exact opened link rfl

theorem second (link : CreateFresh.Linked t owner price sys who a system 0) :
    MakerInit.newPrice owner book price sys pid t = .ok pb u ↔ Second t u owner book price sys pid pb := by
  have op : MakerInit.newPrice owner book price sys pid =
      allocate owner price sys pid 2 82 (prepPrice book) := by
    simp only [MakerInit.newPrice,allocate,prepPrice,GovernRole.assoc,CreateInvoke.pureBind]
  rw [op]
  exact opened link rfl

end Program.MakerInitOpen
