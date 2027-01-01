import MarketReservesPay

namespace Program.MarketReservesFind
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open MarketReservesRule (price vacant)
open MarketReserves (allocate)
open OrderRule (Row)
open CreateBank (funds)
open BankSetupSearch (base Scratch preserved)
open CreateSingle (search)
open MarketReservesPay (Bank Allocated Valid)
open AccountImage (KeyAt)
variable {s args v t : SvmState} {g d sys pid owner space count : Ptr} {rt : StartRule.Runtime}
    {a r y : Row} {id : Key} {seeds : List Bytes} {k : UInt8}

structure Lookup (s args : SvmState) (d pid count : Ptr) (rt : StartRule.Runtime)
    (r : Row) (seeds : List Bytes) : Prop where
  scratch : Scratch s args
  small : count ≤ 5
  key : Address.Stored s (AccountView.keyPtr d) r.raw.account.key
  derives : rt.find seeds = CreateFind.result (base s) (search args (base s) count pid)

variable (h : Lookup s args d pid count rt r seeds)
include h

theorem derived :
    MakerInit.derive d pid (base s) count args = .ok k t ↔
      rt.find seeds = some (r.raw.account.key,k) ∧
      ∃ u, search args (base s) count pid = .ok 0 u ∧ t = CreateFind.finish u (base s) count := by
  have room : (base s).toNat+160 ≤ 2^64 := by
    rw [BankSetupSearch.level h.scratch.room];exact Nat.le_of_lt s.stackSp.toNat_lt
  have image : ∀ w, search args (base s) count pid = .ok 0 w →
      KeyAt w (AccountView.keyPtr d) r.raw.account.key := by
    intro w ok
    exact (OwnerScratch.keepInput h.key.bytes h.key.above (preserved h.scratch ok).1).data
  rw [MakerInitSeeds.derived,h.derives]
  exact CreateFind.returned room h.small image k t

theorem found (hit : rt.find seeds = some (r.raw.account.key,k)) :
    ∃ t, MakerInit.derive d pid (base s) count args = .ok k t := by
  have success := hit
  rw [h.derives] at success
  have witness : ∃ u, search args (base s) count pid = .ok 0 u := by
    cases eq : search args (base s) count pid with
    | err => rw [eq] at success;contradiction
    | ok rc u =>
      rw [eq,CreateFind.result] at success
      split at success
      · next zero => exact ⟨u,by rw [zero]⟩
      · contradiction
  obtain ⟨u,call⟩ := witness
  exact ⟨_,(derived h).mpr ⟨hit,u,call,rfl⟩⟩

omit h

structure Service (s args : SvmState) (g d sys pid owner space count : Ptr) (rt : StartRule.Runtime)
    (a r y : Row) (id : Key) (seeds : List Bytes) : Prop where
  lookup : Lookup s args d pid count rt r seeds
  balance : args.readU64 (d+ABI.accLamportsOffset) = r.funds
  payment : ∀ k, rt.find seeds = some (r.raw.account.key,k) → ∀ w, search args (base s) count pid = .ok 0 w →
    Bank s (CreateFind.finish w (base s) count) g d sys owner space (base s) rt a r y id

abbrev Permit (s : SvmState) (g space : Ptr) (rt : StartRule.Runtime) (r : Row)
    (seeds : List Bytes) (k : UInt8) :=
  rt.find seeds = some (r.raw.account.key,k) ∧ vacant r ∧ price rt r space.toNat ≤ funds s g

variable (q : Service s args g d sys pid owner space count rt a r y id seeds) (ok : Valid a y)
include q

theorem allocated :
    allocate g d sys pid owner space (base s) count args = .ok k t ↔
      ∃ v, MakerInit.derive d pid (base s) count args = .ok k v ∧
        MarketReserves.pay g d sys owner space (base s) r.funds v = .ok () t := by
  have balance : AccountView.lamports d args = .ok r.funds args := by
    rw [← q.balance];rfl
  rw [allocate,CollectSequence.bind balance]
  simp only [bind_ok_iff,OwnerContext.one,pure_ok_iff]
  constructor
  · rintro ⟨_,v,op,_,paid,rfl,rfl⟩
    exact ⟨v,op,paid⟩
  · rintro ⟨v,op,paid⟩
    exact ⟨k,v,op,t,paid,rfl,rfl⟩

include ok

theorem applied (step : allocate g d sys pid owner space (base s) count args = .ok k t) :
    Permit s g space rt r seeds k ∧ Allocated s t g d owner space rt a r id := by
  obtain ⟨v,derive,paid⟩ := (allocated q).mp step
  obtain ⟨hit,w,lookup,rfl⟩ := (derived q.lookup).mp derive
  obtain ⟨can,post⟩ := MarketReservesPay.applied (q.payment k hit w lookup) ok paid
  exact ⟨⟨hit,can⟩,post⟩

theorem possible (permit : Permit s g space rt r seeds k) :
    ∃ t, allocate g d sys pid owner space (base s) count args = .ok k t := by
  obtain ⟨v,derive⟩ := found q.lookup permit.1
  obtain ⟨_,w,lookup,rfl⟩ := (derived q.lookup).mp derive
  obtain ⟨t,pay⟩ := (MarketReservesPay.allowed (q.payment k permit.1 w lookup) ok).mpr permit.2
  exact ⟨t,(allocated q).mpr ⟨_,derive,pay⟩⟩

end Program.MarketReservesFind
