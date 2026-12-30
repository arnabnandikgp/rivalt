import MakerExitOutcome

namespace Program.MakerExitComplete
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
variable {s t u : SvmState} {p o a b pid len count : Ptr}
  {owner reg m : Raw} {e : MakerExitRequest.Env} {xs : List SerializedAccSpec}
  {keys : Nat → Key}
open MakerExitRoute MakerExitBound MakerExitLookup
open MakerExitRequest (registrationSeeds marginSeeds authorized)
open BankWire
open BankTable (descriptor)
open MakerWire (row)
open MakerExitBank MakerExitAccess
variable (h : Context s p xs len e keys)
variable {post : SvmState} {rr mm : Raw} {code : Ptr}
open MakerExitSigned
open MakerSigned (rows)
open MakerExitReadback (Output)
open MakerExitOutcome (Denied outcome)

def Receipt (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : MakerExitRequest.Env) (keys : Nat → Key) : SvmStep Unit → Prop
  | .ok _ post => Accept s p xs len e keys ∧ Output s post p xs len e
  | .err c post => ¬Accept s p xs len e keys ∧ traceOf post = traceOf s ∧
      OwnerReceipt.visible s (.err c post) = s

include h

theorem complete : Receipt s p xs len e keys (MakerExit.entry p s) := by
  rcases outcome h with ⟨yes,t,ok,out⟩ | ⟨no,c,t,err,quiet,_⟩
  · rw [ok];exact ⟨yes,out⟩
  · rw [err];exact ⟨no,quiet,rfl⟩

theorem accepted : Accept s p xs len e keys ↔
    ∃ post, MakerExit.entry p s = .ok () post ∧ Output s post p xs len e := by
  constructor
  · intro yes
    exact ((outcome h).resolve_right (fun no => no.1 yes)).2
  · rintro ⟨_,ok,_⟩
    have proof := complete h
    rw [ok,Receipt] at proof
    exact proof.1

theorem refused : ¬Accept s p xs len e keys ↔ Denied s p := by
  constructor
  · intro no
    exact ((outcome h).resolve_left (fun good => no good.1)).2
  · rintro ⟨_,_,err,_⟩
    have proof := complete h
    rw [err,Receipt] at proof
    exact proof.1

theorem noReuse (ok : MakerExit.entry p s = .ok () post) :
    (∀ env who other, authorized env who (row post p xs 1) other = false) ∧
    (∀ env who other, authorized env who other (row post p xs 2) = false) := by
  have proof := complete h
  rw [ok,Receipt] at proof
  have three := proof.1.1
  have exec := proof.2.2.2.1
  have actor : row post p xs 0 = row s p xs 0 :=
    proof.2.1.sameRecord 0 (by omega) (by unfold MakerExitReadback.Writes;decide)
  rw [rows three,rows three,actor] at exec
  exact (MakerExitRequest.retired exec).2

end Program.MakerExitComplete
