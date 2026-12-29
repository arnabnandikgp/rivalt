import BankRefreshPost

namespace Program.BankReopen
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open Governance OwnerEvents BankWire BankAuthority BankServices
variable {s t u v : SvmState} {p previous len q : Ptr} {xs ys : List SerializedAccSpec}
    {e env : Governance.Env} {x : ActivateAdmission.Slots} {r : ActivateAdmission.Rows} {ix : Bytes}
open BankRefreshPost BankRefreshFields BankActivePost BankTable
variable {lookup : Derive}

/-! Two signed invocations can have different privileges and positions.
The caller supplies continuity only for the state and snapshot bytes. -/
def Carried (t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (r : ActivateAdmission.Rows) :=
  r.st.data = (row t p xs 2).data ∧ r.a.data = (row t p xs 3).data

variable (post : Result s t p xs previous e lookup)
    (carry : Carried t p xs r)
    (activate : ActivateInput.Linked u q ys len x env r ix)
include post carry

theorem inputs :
    word r.a 169 = word r.st 42 ∧ word r.st 42 = word (row s p xs 2) 42 ∧
    byte r.a 213 = byte (row s p xs 3) 213 ∧
    (word r.a 230).toNat = (word (row s p xs 3) 230).toNat+1 ∧
    field r.a 181 49 = field (row s p xs 3) 181 49 ∧
    field r.a 238 5 = field (row s p xs 3) 238 5 := by
  have count := post.2.2.2.1
  have st := post.1.sameRecord 2 (by omega) (by simp [BankRefreshPost.writes])
  have update := post.2.1
  obtain ⟨_,block,lock,tail⟩ := preserved update.other
  simp only [word,byte,field,carry.1,carry.2,st]
  exact ⟨update.revision,True.intro,lock,update.sequence,block,tail⟩

include activate

theorem blocked (hold : byte (row s p xs 3) 213 ≠ 0 ∨
    2^64 ≤ (word (row s p xs 3) 230).toNat+2) :
    ∃ code scratch, Activate.entry q u = .err code scratch ∧
      OwnerReceipt.visible u (Activate.entry q u) = u := by
  obtain ⟨_,_,eq,step,_⟩ := inputs post carry
  apply BankActivate.held activate
  rw [eq,step]
  exact hold.imp_right Or.inl

theorem old (wrong : ActivateInput.rev ix ≠ word (row s p xs 2) 42) :
    ∃ code scratch, Activate.entry q u = .err code scratch ∧
      OwnerReceipt.visible u (Activate.entry q u) = u := by
  apply BankActivate.refusal activate
  intro rule
  exact wrong (rule.2.2.1.symm.trans (inputs post carry).2.1)

omit carry activate in
theorem reopened (tab : Table u q ys len)
    (link : ActivateInput.Linked u q ys len (ActivateRoute.slots q ys len) env (rows u q ys) (message u q ys len))
    (passed : Carried t p xs (rows u q ys)) (ok : Activate.entry q u = .ok () v) :
    byte (row v q ys 4) 50 = 2 ∧
    (word (row v q ys 4) 42).toNat = (word (row s p xs 2) 42).toNat+1 ∧
    word (row v q ys 5) 169 = word (row v q ys 4) 42 ∧
    (word (row v q ys 5) 230).toNat = (word (row s p xs 3) 230).toNat+2 ∧
    field (row v q ys 5) 181 49 = field (row s p xs 3) 181 49 ∧
    field (row v q ys 5) 238 5 = field (row s p xs 3) 238 5 := by
  obtain ⟨_,st,_,seq,block,tail⟩ := inputs post passed
  obtain ⟨next,status,_,rev,bump,keep⟩ := BankActivePost.counters tab link ok
  change word (row u q ys 4) 42 = _ at st
  change (word (row u q ys 5) 230).toNat = _ at seq
  rw [st] at next
  rw [seq] at bump
  exact ⟨status,next,rev,bump,(keep _ _ (by decide) (by decide)).trans block,
    (keep _ _ (by decide) (by decide)).trans tail⟩

end Program.BankReopen
