import MakerFields

namespace Program.MakerComplete
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
variable {s t u post : SvmState} {p book acc actor ix clk : Ptr} {e : MakerRule.Env}
    {q : Terms} {a b who : Raw} {msg : Bytes} {epoch prev anchor slot time code : Ptr}
open MakerDynamic
open GovernInput GovernCheck
variable {pid len count : Ptr} {xs : List SerializedAccSpec} {keys : Nat → Key}
open BankWire MakerGuard MakerRoute MakerWire
open BankTable (descriptor)
variable (h : Context s p xs len e keys)
open MakerEntered MakerSigned

open MakerOutcome (Denied outcome)
open MakerReadback (Matches)

def Output (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : MakerRule.Env) :=
  Matches s post p xs len e ∧
  MakerFields.Changed e (row s p xs 1) (row s p xs 2) (row post p xs 2) (message s p xs len)

def Receipt (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : MakerRule.Env) (keys : Nat → Key) : SvmStep Unit → Prop
  | .ok _ post => Accept s p xs len e keys ∧ Output s post p xs len e
  | .err code post => ¬Accept s p xs len e keys ∧ traceOf post = traceOf s ∧
      OwnerReceipt.visible s (.err code post) = s

include h

theorem committed (yes : Accept s p xs len e keys) (effect : Effect s post p xs len e) :
    Output s post p xs len e := by
  obtain ⟨_,_,_,ready,valid⟩ := (decision h).mp yes
  have width := (MakerGuard.size ready).2
  refine ⟨MakerReadback.readback h yes effect,?_⟩
  rw [MakerReadback.price effect width]
  exact MakerFields.fields width valid.2

theorem complete : Receipt s p xs len e keys (MakerPublish.entry p s) := by
  rcases outcome h with ⟨yes,t,ok,effect⟩ | ⟨no,c,t,err,quiet,_⟩
  · rw [ok]
    exact ⟨yes,committed h yes effect⟩
  · rw [err]
    exact ⟨no,quiet,rfl⟩

theorem accepted : Accept s p xs len e keys ↔
    ∃ post, MakerPublish.entry p s = .ok () post ∧ Output s post p xs len e := by
  constructor
  · intro yes
    obtain ⟨post,ok,effect⟩ := ((outcome h).resolve_right (fun no => no.1 yes)).2
    exact ⟨post,ok,committed h yes effect⟩
  · rintro ⟨post,ok,_⟩
    have con := complete h
    rw [ok,Receipt] at con
    exact con.1

theorem refused : ¬Accept s p xs len e keys ↔ Denied s p := by
  constructor
  · intro no
    exact ((outcome h).resolve_left (fun good => no good.1)).2
  · rintro ⟨_,_,err,_⟩
    have con := complete h
    rw [err,Receipt] at con
    exact con.1

end Program.MakerComplete
