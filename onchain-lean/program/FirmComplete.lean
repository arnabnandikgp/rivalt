import FirmOutcome

namespace Program.FirmComplete
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
variable {s t u post : SvmState} {p o a b pid ix clk len count : Ptr}
    {actor book out : Raw} {msg : Bytes} {move : Bool}
    {xs : List SerializedAccSpec} {keys : Nat → Key}
open FirmRule
variable {e : FirmRule.Env}
open FirmRoute
open BankWire
open MakerWire (row)
open BankTable (descriptor)
open FirmBank
variable (h : Context s p xs len e keys)
open FirmEntered
open FirmReadback (Output)
open FirmOutcome (Denied outcome)

def Receipt (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) (move : Bool) : SvmStep Unit → Prop
  | .ok _ post => Accept s p xs len e keys move ∧ Output s post p xs len e move
  | .err c post => ¬Accept s p xs len e keys move ∧ traceOf post = traceOf s ∧
      OwnerReceipt.visible s (.err c post) = s

include h

theorem complete (tag : Select s p len xs move) :
    Receipt s p xs len e keys move (FirmChange.entry p s) := by
  rcases outcome h tag with ⟨yes,t,ok,out⟩ | ⟨no,c,t,err,quiet,_⟩
  · rw [ok];exact ⟨yes,out⟩
  · rw [err];exact ⟨no,quiet,rfl⟩

theorem accepted (tag : Select s p len xs move) : Accept s p xs len e keys move ↔
    ∃ post, FirmChange.entry p s = .ok () post ∧ Output s post p xs len e move := by
  constructor
  · intro yes
    exact ((outcome h tag).resolve_right (fun no => no.1 yes)).2
  · rintro ⟨_,ok,_⟩
    have proof := complete h tag
    rw [ok,Receipt] at proof
    exact proof.1

theorem refused (tag : Select s p len xs move) : ¬Accept s p xs len e keys move ↔ Denied s p := by
  constructor
  · intro no
    exact ((outcome h tag).resolve_left (fun good => no good.1)).2
  · rintro ⟨_,_,err,_⟩
    have proof := complete h tag
    rw [err,Receipt] at proof
    exact proof.1

theorem repriced (tag : Select s p len xs true) :
    Receipt s p xs len e keys true (FirmChange.entry p s) := complete h tag

theorem repriceRefused (tag : Select s p len xs true) :
    ¬Accept s p xs len e keys true ↔ Denied s p := refused h tag

theorem revoked (tag : Select s p len xs false) :
    Receipt s p xs len e keys false (FirmChange.entry p s) := complete h tag

theorem revokeRefused (tag : Select s p len xs false) :
    ¬Accept s p xs len e keys false ↔ Denied s p := refused h tag

theorem stale (tag : Select s p len xs move) (ok : FirmChange.entry p s = .ok () post)
    (env : Env) (who : Raw) (next : Bool) :
    current env who (row post p xs 1) (arg s p xs len) next = false := by
  have proof := complete h tag
  rw [ok,Receipt] at proof
  have old := proof.1.2.2.2.1
  have step := proof.2.2.2.2.1.1
  simp only [current,Bool.and_eq_true,beq_iff_eq] at old
  have ne : word (row post p xs 1) 114 ≠ value (arg s p xs len) 8 := by
    intro eq
    rw [eq,old.1.2] at step
    omega
  simp [current,ne]

theorem inactive (tag : Select s p len xs false) (ok : FirmChange.entry p s = .ok () post)
    (env : Env) (who : Raw) (message : Bytes) (next : Bool) :
    current env who (row post p xs 1) message next = false := by
  have proof := revoked h tag
  rw [ok,Receipt] at proof
  have fields := proof.2.2.2.2.1.2.2.2.2
  simp only [Bool.false_eq_true,ite_false] at fields
  simp [current,fields.2.1]

end Program.FirmComplete
