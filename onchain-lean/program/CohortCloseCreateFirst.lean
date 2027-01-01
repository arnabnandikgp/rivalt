import CohortCloseCreateFind

namespace Program.CohortCloseCreateFirst
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open AccountView (keyPtr)
open BankSetupSearch (base preserved)
open CreateSingle (search)
open CreateBank (funds)
open MarketReservesPay (Valid Allocated)
open MarketReservesFind (Permit)
open CohortCloseCreate (frozen first)
open CohortCloseCreateSeeds (receiptArgs)
variable {s t u v : SvmState} {g d r sys pid ix : Ptr} {rt : StartRule.Runtime}
variable {k : UInt8} {seeds : List Bytes} {a dst y : OrderRule.Row}

open CohortCloseCreateFind (finish returned)

structure Service (s : SvmState) (g d r sys pid ix : Ptr) (rt : StartRule.Runtime)
    (a dst y : Row) (seeds : List Bytes) : Prop where
  room : 160 ≤ s.stackSp.toNat
  key : Address.Stored s (keyPtr r) dst.raw.account.key
  derives : rt.find seeds = CreateFind.result (base s)
    (search (receiptArgs s d ix) (base s) 6 pid)
  balance : (receiptArgs s d ix).readU64 (r+ABI.accLamportsOffset) = dst.funds
  payment : ∀ k, rt.find seeds = some (dst.raw.account.key,k) → ∀ w,
    search (receiptArgs s d ix) (base s) 6 pid = .ok 0 w →
    MarketReservesPay.Bank s (finish w (base s)) g r sys pid 370 (base s + 16)
      rt a dst y rt.env.program

variable (h : Service s g d r sys pid ix rt a dst y seeds)
include h

theorem found :
    CohortCloseCreate.derive r pid (base s) (receiptArgs s d ix) = .ok k t ↔
      rt.find seeds = some (dst.raw.account.key,k) ∧
      ∃ u, search (receiptArgs s d ix) (base s) 6 pid = .ok 0 u ∧
        t = finish u (base s) := by
  have room : (base s).toNat+160 ≤ 2^64 := by
    rw [BankSetupSearch.level h.room];exact Nat.le_of_lt s.stackSp.toNat_lt
  have scratch := CohortCloseCreateSeeds.receipt h.room d ix
  have image : ∀ w, search (receiptArgs s d ix) (base s) 6 pid = .ok 0 w →
      AccountImage.KeyAt w (keyPtr r) dst.raw.account.key := by
    intro w ok
    exact (OwnerScratch.keepInput h.key.bytes h.key.above (preserved scratch ok).1).data
  rw [h.derives]
  exact returned room image k t

theorem paid :
    frozen g d r sys pid ix s = .ok k t ↔
      rt.find seeds = some (dst.raw.account.key,k) ∧
      ∃ u, search (receiptArgs s d ix) (base s) 6 pid = .ok 0 u ∧
        MarketReserves.pay g r sys pid 370 (base s + 16) dst.funds (finish u (base s)) = .ok () t := by
  have same : AccountView.lamports r (receiptArgs s d ix) = .ok dst.funds (receiptArgs s d ix) := by
    rw [← h.balance]
    rfl
  rw [CohortCloseCreateSeeds.firstStep,first,CollectSequence.bind same]
  simp only [bind_ok_iff,OwnerContext.one,pure_ok_iff]
  constructor
  · rintro ⟨_,v,get,_,pay,rfl,rfl⟩
    obtain ⟨hit,w,call,rfl⟩ := (found h).mp get
    exact ⟨hit,w,call,pay⟩
  · rintro ⟨hit,w,call,pay⟩
    exact ⟨k,_,(found h).mpr ⟨hit,w,call,rfl⟩,t,pay,rfl,rfl⟩

variable (valid : Valid a y)
include valid

theorem applied (step : frozen g d r sys pid ix s = .ok k t) :
    Permit s g 370 rt dst seeds k ∧ Allocated s t g r pid 370 rt a dst rt.env.program := by
  obtain ⟨hit,w,lookup,pay⟩ := (paid h).mp step
  obtain ⟨can,post⟩ := MarketReservesPay.applied (h.payment k hit w lookup) valid pay
  exact ⟨⟨hit,can⟩,post⟩

theorem possible (permit : Permit s g 370 rt dst seeds k) :
    ∃ t, frozen g d r sys pid ix s = .ok k t := by
  have hit := permit.1
  rw [h.derives] at hit
  have success : ∃ w, search (receiptArgs s d ix) (base s) 6 pid = .ok 0 w := by
    cases eq : search (receiptArgs s d ix) (base s) 6 pid with
    | err => rw [eq] at hit;contradiction
    | ok rc w =>
      rw [eq,CreateFind.result] at hit
      split at hit
      · next zero => exact ⟨w,by rw [zero]⟩
      · contradiction
  obtain ⟨w,lookup⟩ := success
  obtain ⟨t,pay⟩ := (MarketReservesPay.allowed (h.payment k permit.1 w lookup) valid).mpr permit.2
  exact ⟨t,(paid h).mpr ⟨permit.1,w,lookup,pay⟩⟩

end Program.CohortCloseCreateFirst
