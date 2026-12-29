import BankActiveLane

namespace Program.BankActiveShard
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open Governance OwnerEvents BankWire BankAuthority BankTable BankActivePost
variable {s t u v : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {keys : Nat → Key} {i j n : Nat}
open BankActiveInput GovernInput GovernCheck
variable {used : Nat} {w : SvmState}
open BankObserved OwnerScratch GovernLookup
variable {q pid d m code : Ptr}
open ActivateCounterKey
variable {mp acc shard : Ptr}

theorem findFrame (room : 104 ≤ s.stackSp.toNat) (ok : find mp acc pid s = .ok () t) :
    Frame s t 104 := by
  have alloc : stackAlloc 104 s = .ok (buf s) {s with stackSp := buf s} := rfl
  have step : find mp acc pid s =
      match search s mp acc pid with
      | .ok rc u => (do
          SolanaM.require (rc == 0) 6013
          requireKeyEq (buf s+64) (AccountView.keyPtr acc) 6013
          SolanaM.require ((← loadU8 (buf s) 96) == (← loadU8 (AccountView.dataPtr acc) 9))
            6013 : SolanaM Unit) u
      | .err code u => .err code u := by
    simp only [find,Bind.bind,SolanaM.bind,alloc,Owner.seed,storeU32,rawStoreU32,storeU64,rawStoreU64,
      search,args,OwnerScratch.pair]
    cases ret : search s mp acc pid <;> unfold search args OwnerScratch.pair at ret <;> rw [ret]
  rw [step] at ok
  cases call : search s mp acc pid with
  | err => rw [call] at ok;contradiction
  | ok rc u =>
    rw [call] at ok
    simp only [bind_ok_iff,OwnerContext.one,require_ok_iff,requireKeyEq_ok_iff,
      beq_iff_eq] at ok
    obtain ⟨a,⟨zero,eq⟩,b,⟨_,eq2⟩,last⟩ := ok
    subst a b rc
    have same : t = u := by
      simp [loadU8,rawLoadU8] at last
      grind
    subst t
    exact BankCounterFrame.returned room call

theorem counter (room : 104 ≤ s.stackSp.toNat) (ok : Activate.counter m p pid s = .ok shard t) :
    Checked s p pid 59 ∧ Frame s t 104 := by
  rw [ActivateCounter.parts,bind_ok_iff] at ok
  obtain ⟨i,u,inspect,tail⟩ := ok
  rw [ActivateCounter.inspect,bind_ok_iff,OwnerContext.one] at inspect
  obtain ⟨a,header,read⟩ := inspect
  obtain ⟨check,eq⟩ := BankObserved.header header
  subst a
  have same : u = s := by
    simp only [bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,require_ok_iff] at read
    simp [loadU8,rawLoadU8,loadU64,rawLoadU64,Pure.pure,SolanaM.pure] at read
    grind
  subst u
  rw [bind_ok_iff,OwnerContext.one] at tail
  obtain ⟨z,call,last⟩ := tail
  cases last
  exact ⟨check,findFrame room call⟩

end Program.BankActiveShard
