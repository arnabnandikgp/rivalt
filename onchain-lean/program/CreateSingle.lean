import CreateBank

namespace Program.CreateSingle
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance CreateFresh CreateBank AccountImage

/-! Common open-account rule following the instruction-specific seed
stores. The external bank contract is needed only on a matching lookup.
The caller supplies the continuation's exact checks and writes. -/

abbrev search (args : SvmState) (buf count pid : Ptr) :=
  CreateFind.lookup args buf count pid

structure Mapping (s args : SvmState) (g d sys pid buf count space : Ptr)
    (e : Env) (a p y : Raw) (seeds : List Bytes) : Prop where
  input : Linked s g d sys a p y 0
  room : buf.toNat + 160 ≤ 2^64
  small : count ≤ 5
  derives : e.derive seeds = CreateFind.result buf (search args buf count pid)
  image : ∀ u, search args buf count pid = .ok 0 u → KeyAt u (AccountView.keyPtr d) p.account.key
  schedule : ∀ u, search args buf count pid = .ok 0 u → (CreateFind.finish u buf count).rent = s.rent
  bank : Ready a p y 0 → ∀ b, e.derive seeds = some (p.account.key,b) →
    ∀ u, search args buf count pid = .ok 0 u →
    Bank (CreateFind.finish u buf count) g d sys pid space buf a.account.key e.runtime.clearing (funds s g)

def Opened (s args w : SvmState) (g d sys pid buf count space : Ptr) (b : UInt8) : Prop :=
  Create.fresh g d sys s = .ok () s ∧
  ∃ t, Create.find d pid buf count args = .ok b t ∧ Create.invoke g d sys pid space buf t = .ok () w

def Permitted (s : SvmState) (g space : Ptr) (e : Env) (a p y : Raw)
    (seeds : List Bytes) (b : UInt8) : Prop :=
  Ready a p y 0 ∧ e.derive seeds = some (p.account.key,b) ∧ cost s space ≤ funds s g

variable {s args : SvmState} {g d sys pid buf count space : Ptr}
    {e : Env} {a p y : Raw} {seeds : List Bytes} {b : UInt8}

theorem allocation (m : Mapping s args g d sys pid buf count space e a p y seeds)
    {w : SvmState} (h : Opened s args w g d sys pid buf count space b) :
    Permitted s g space e a p y seeds b ∧
      Allocated w g d pid space a.account.key e.runtime.clearing (funds s g) (cost s space) := by
  obtain ⟨start,t,find,invoke⟩ := h
  have ready := ((fresh m.input).mp start).1
  obtain ⟨addr,u,call,rfl⟩ := (CreateFind.returned m.room m.small m.image b t).mp find
  rw [← m.derives] at addr
  obtain ⟨enough,alloc⟩ := created (m.bank ready b addr u call) invoke
  unfold cost at enough alloc
  rw [m.schedule u call] at enough alloc
  exact ⟨⟨ready,addr,enough⟩,alloc⟩

theorem admissible (m : Mapping s args g d sys pid buf count space e a p y seeds) :
    (∃ w, Opened s args w g d sys pid buf count space b) ↔ Permitted s g space e a p y seeds b := by
  constructor
  · rintro ⟨w,h⟩
    exact (allocation m h).1
  · rintro ⟨ready,addr,paid⟩
    have success := addr
    rw [m.derives] at success
    have witness : ∃ u, search args buf count pid = .ok 0 u := by
      cases eq : search args buf count pid with
      | err => rw [eq] at success;contradiction
      | ok rc u =>
        rw [eq,CreateFind.result] at success
        split at success
        · next zero => exact ⟨u,by rw [zero]⟩
        · contradiction
    obtain ⟨u,call⟩ := witness
    have price : cost (CreateFind.finish u buf count) space = cost s space := by
      unfold cost;rw [m.schedule u call]
    obtain ⟨w,invoke⟩ := (funded (m.bank ready b addr u call)).mpr (by rw [price];exact paid)
    exact ⟨w,(fresh m.input).mpr ⟨ready,rfl⟩,_,(CreateFind.returned m.room m.small m.image b _).mpr
      ⟨success,u,call,rfl⟩,invoke⟩

end Program.CreateSingle
