import BankRetireEffect

namespace Program.BankRetireComplete
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankPair BankWire BankCalls
variable {xs : List SerializedAccSpec} {r : Runtime} {keys : Nat → Key}
    {addr dst : SerializedAccSpec} {sender margin result : Raw}
    (env : BankOwner.Environment s p xs len r) (serial : BankAlias.Canonical xs keys)
    (size : 8 ≤ len) (tag : (message s p xs len).take 8 = OwnerRetire.closeTag)
open BankOwnerNames
open BankRetireEffect BankRetireRequest BankWireSupport
include env serial size tag

theorem committed (ok : OwnerWire.entry p s = .ok () t) :
    Request s p xs len r keys ∧ ∃ a d, xs = [a,d] ∧ Effect s t p a d len r := by
  by_cases n : xs.length = 2
  · obtain ⟨a,d,rfl⟩ := BankOwner.two n
    have out := effect (env.runtime a d rfl) size tag ok
    have inv := out.bank.invocation
    have diff := (names serial).mp ⟨inv.owner,inv.margin⟩
    have named := accounts (s := s) (p := p) serial diff
    have active := (BankPolicy.retiring.mp ⟨_,out.output⟩)
    exact ⟨⟨size,diff,a,d,rfl,tag,named.1,named.2,active⟩,a,d,rfl,out⟩
  rw [BankWirePair.other env.wire n] at ok
  obtain ⟨_,_,err,_⟩ := BankArity.refused env.wire n size (.inl tag)
  rw [ok] at err
  contradiction

theorem decision :
    GovernProof.Success (OwnerWire.entry p s) ↔ Request s p xs len r keys := by
  constructor
  · rintro ⟨_,step⟩
    exact (committed env serial size tag step).1
  rintro ⟨_,diff,a,d,rfl,_,_,_,terms⟩
  have h := env.runtime a d rfl
  obtain ⟨z,valid⟩ := BankPolicy.retiring.mpr terms
  exact BankWireResult.accepted h (closePath h size tag) ((names serial).mpr diff)
    ((OwnerContract.retire_iff ..).mpr valid)

theorem refused : ¬ Request s p xs len r keys ↔ Refused s p := by
  rw [← decision env serial size tag]
  constructor
  · intro no
    by_cases n : xs.length = 2
    · obtain ⟨a,d,rfl⟩ := BankOwner.two n
      exact BankWireSupport.refused (closePath (env.runtime a d rfl) size tag) no
    unfold Refused
    rw [BankWirePair.other env.wire n]
    exact BankArity.refused env.wire n size (.inl tag)
  rintro ⟨_,_,err,_⟩ ⟨_,ok⟩
  rw [err] at ok
  contradiction

theorem complete :
    (Request s p xs len r keys ↔ ∃ t a d, OwnerWire.entry p s = .ok () t ∧
      xs = [a,d] ∧ Effect s t p a d len r) ∧
    (¬ Request s p xs len r keys ↔ Refused s p) := by
  refine ⟨⟨?_,?_⟩,refused env serial size tag⟩
  · intro yes
    obtain ⟨t,ok⟩ := (decision env serial size tag).mpr yes
    obtain ⟨a,d,eq,out⟩ := (committed env serial size tag ok).2
    exact ⟨t,a,d,ok,eq,out⟩
  rintro ⟨_,_,_,ok,_⟩
  exact (committed env serial size tag ok).1

end Program.BankRetireComplete
