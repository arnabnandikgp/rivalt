import BankGrantReceipt

namespace Program.BankGrantComplete
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankWire BankPair BankCalls BankWirePair BankWireSupport BankOwnerNames BankMandate
variable {xs : List SerializedAccSpec} {r : Runtime} {keys : Nat → Key}
    {a d : SerializedAccSpec} (env : BankOwner.Environment s p xs len r)
    (serial : BankAlias.Canonical xs keys)
    (size : 8 ≤ len) (tag : (message s p xs len).take 8 = OwnerGrant.tag)
open BankGrantReceipt
include env size tag

theorem wrong (no : ¬ 49 ≤ len ∨ xs.length ≠ 2) : Refused s p := by
  by_cases full : 49 ≤ len
  · exact BankWireWrong.denied env.wire size (.inr ⟨tag,full⟩) (no.resolve_left (fun h => h full))
  exact BankGrantShort.refused env size tag full

include serial

theorem committed (ok : OwnerWire.entry p s = .ok () t) :
    Request s p xs len r keys ∧ ∃ a d, xs = [a,d] ∧ Effect s t p a d len r := by
  have needs : 49 ≤ len ∧ xs.length = 2 := by
    by_cases yes : 49 ≤ len ∧ xs.length = 2
    · exact yes
    obtain ⟨_,_,err,_⟩ := wrong env size tag (by
      by_cases full : 49 ≤ len
      · exact .inr fun n => yes ⟨full,n⟩
      exact .inl full)
    rw [ok] at err
    contradiction
  obtain ⟨a,d,rfl⟩ := BankOwner.two needs.2
  have out := effect (env.runtime a d rfl) needs.1 tag ok
  have inv := out.bank.invocation
  have diff := (names serial).mp ⟨inv.owner,inv.margin⟩
  have named := accounts (s := s) (p := p) serial diff
  have active := BankPolicy.granting.mp ⟨_,out.output⟩
  exact ⟨⟨needs.1,diff,a,d,rfl,tag,named.1,named.2,active⟩,a,d,rfl,out⟩

theorem decision :
    GovernProof.Success (OwnerWire.entry p s) ↔ Request s p xs len r keys := by
  constructor
  · rintro ⟨_,step⟩
    exact (committed env serial size tag step).1
  rintro ⟨full,diff,a,d,rfl,_,_,_,terms⟩
  have h := env.runtime a d rfl
  obtain ⟨z,valid⟩ := BankPolicy.granting.mpr terms
  obtain ⟨sel,sz⟩ := form tag full
  exact BankWireResult.accepted h (grantPath h full tag) ((names serial).mpr diff)
    ((OwnerContract.delegate_iff _ _ _ _ _ z sel sz).mpr valid)

theorem refused : ¬ Request s p xs len r keys ↔ Refused s p := by
  rw [← decision env serial size tag]
  constructor
  · intro no
    by_cases yes : 49 ≤ len ∧ xs.length = 2
    · obtain ⟨a,d,rfl⟩ := BankOwner.two yes.2
      exact BankWireSupport.refused (grantPath (env.runtime a d rfl) yes.1 tag) no
    exact wrong env size tag (by
      by_cases full : 49 ≤ len
      · exact .inr fun n => yes ⟨full,n⟩
      exact .inl full)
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

end Program.BankGrantComplete
