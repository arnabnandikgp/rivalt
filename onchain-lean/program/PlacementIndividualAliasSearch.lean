import PlacementSeekSelect
import LaneCashProbe

namespace Program.PlacementIndividualAliasSearch
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind)
open PlacementSeekMask (Original)
open PlacementBankTail (count)
variable {s t u v w z : SvmState} {ctx p len q acc slot buf pid n a : Ptr}
    {xs : List SerializedAccSpec} {m d i : Nat}

/-- Recover the actual returned bytes, irrespective of the directory.
Only successful searches are needed for the duplicate-account argument. -/
theorem derive (room : 40 ≤ s.stackSp.toNat)
    (ok : CollectLookup.derive ctx buf n s = .ok q t) :
    GovernInput.Frame s t 40 ∧ ∃ k, AccountImage.KeyAt t q k := by
  let b := CollectCall.target s
  let y := {s with stackSp := b}
  have alloc : stackAlloc 40 s = .ok b y := rfl
  have get : loadU64 ctx 0 y = .ok (y.readU64 ctx) y := by
    simp only [loadU64,rawLoadU64,UInt64.add_zero]
  rw [CollectLookup.derive,bind alloc,bind get,bind_ok_iff] at ok
  obtain ⟨code,z,op,done⟩ := ok
  simp only [Owner.check,bind_ok_iff,OwnerContext.one,require_ok_iff,beq_iff_eq,pure_ok_iff] at done
  obtain ⟨v,⟨eq,same⟩,dest,ret⟩ := done
  subst code v q t
  have res : CollectCall.call s ctx buf n = .ok 0 z := op
  let k := BankWire.identity (readPubkey z b)
  have answer : Address.result (CollectCall.call s ctx buf n) b = some k := by rw [res];rfl
  obtain ⟨t,hit,key,fr⟩ := CollectCall.returned room answer
  have actual := CollectCall.actual res
  rw [actual] at hit
  cases hit
  exact ⟨fr,k,key⟩

theorem start (room : 112 ≤ s.stackSp.toNat)
    (ok : CollectPath.start slot pid s = .ok buf t) :
    buf = CollectMarket.buffer s ∧ GovernInput.Frame s t 112 := by
  let b := CollectMarket.buffer s
  change (do
    Owner.check ((← tryFindProgramAddress b 2 pid (b+64) (b+96)) == 0)
    storeU64 b 48 0x65746174736d
    return b : SolanaM Ptr) (CollectMarket.args s slot) = _ at ok
  rw [bind_ok_iff] at ok
  obtain ⟨code,z,op,done⟩ := ok
  rw [bind_ok_iff,OwnerContext.one] at done
  obtain ⟨v,check,rest⟩ := done
  rw [Owner.check,require_ok_iff,beq_iff_eq] at check
  obtain ⟨eq,same⟩ := check
  subst code v
  have res : CollectMarket.search s slot pid = .ok 0 z := op
  let k := BankWire.identity (readPubkey z (b+64))
  have answer : Address.result (CollectMarket.search s slot pid) (b+64) = some k := by rw [res];rfl
  obtain ⟨u,hit,fr,_⟩ := CollectMarket.returned room answer
  rw [CollectMarket.ran res] at hit
  cases hit
  change SvmStep.ok b (CollectMarket.rename z b) = .ok buf t at rest
  have both := SvmStep.ok.inj rest
  rw [← both.2]
  exact ⟨both.1.symm,fr⟩

end Program.PlacementIndividualAliasSearch
