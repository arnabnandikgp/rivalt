import MakerQuoteFields

namespace Program.MakerQuoteComplete
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerQuoteRoute (gate prepare Select update)
open MakerQuoteBank (Context)
open MakerWire (row)
open MakerDynamic (data)
open BankWire (message)
open GovernInput GovernCheck
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
  {e : MakerRule.Env} {keys : Nat → Key}
variable (h : Context s p xs len e keys)
open MakerQuoteSigned (Expected decision)
open MakerQuoteReply (Returned)
variable {bs : Bytes} {code : Ptr}
open MakerQuoteOutcome (Denied outcome)

def Output (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : MakerRule.Env) (bs : Bytes) :=
  Returned s t bs ∧ t.returnData = bs ∧ t.returnDataProgramId = Governance.asBytes e.program ∧
    MakerQuoteFields.Detail (row s p xs 0) (row s p xs 1) (message s p xs len) bs e

def Receipt (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : MakerRule.Env) (keys : Nat → Key) : SvmStep Unit → Prop
  | .ok _ post =>
    Expected s p xs len e keys post.returnData ∧ Output s post p xs len e post.returnData
  | .err c post =>
    (∀ bs, ¬Expected s p xs len e keys bs) ∧ traceOf post = traceOf s ∧
    OwnerReceipt.visible s (.err c post) = s

include h

theorem complete : Receipt s p xs len e keys (MakerQuote.entry p s) := by
  rcases outcome h with ⟨bs,t,yes,ok,out⟩|⟨no,c,t,err,quiet,_⟩
  · rw [ok,Receipt]
    have tr := out.1
    simp only [traceOf,Prod.mk.injEq] at tr
    have reply : t.returnData = bs := tr.2.2.2.2.2.1
    have id : t.returnDataProgramId = s.callerProgramId := tr.2.2.2.2.2.2.1
    rw [reply]
    exact ⟨yes,out,reply,id.trans h.caller,MakerQuoteFields.detail h yes⟩
  · rw [err]
    exact ⟨no,quiet,rfl⟩

theorem accepted :
    Expected s p xs len e keys bs ↔
    ∃ post, MakerQuote.entry p s = .ok () post ∧ Output s post p xs len e bs := by
  have proof := complete h
  constructor
  · intro yes
    cases op : MakerQuote.entry p s with
    | ok r post =>
      rw [op,Receipt] at proof
      have eq := ((decision h).mp yes).2.2.2.2.2
      have same := ((decision h).mp proof.1).2.2.2.2.2
      rw [eq.trans same.symm]
      exact ⟨post,rfl,proof.2⟩
    | err c post => rw [op,Receipt] at proof;exact (proof.1 bs yes).elim
  · rintro ⟨post,op,out⟩
    rw [op,Receipt] at proof
    rw [← out.2.1]
    exact proof.1

theorem refused : (∀ bs, ¬Expected s p xs len e keys bs) ↔ Denied s p := by
  constructor
  · intro no
    exact ((outcome h).resolve_left (by rintro ⟨bs,_,yes,_⟩;exact no bs yes)).2
  · rintro ⟨c,t,err,_⟩
    have proof := complete h
    rw [err,Receipt] at proof
    exact proof.1

end Program.MakerQuoteComplete
