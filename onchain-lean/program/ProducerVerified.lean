import ProducerResponse

namespace Program.ProducerVerified
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open ProducerRule ProducerSlice ProducerResponse GovernInput
variable {s t : SvmState} {p d expected code : Ptr} {a b : Raw} {k : Key}

/-- Inputs come from the enclosing parser. Neither the two identities, the loader
relationship nor the expected digest need be valid. -/
structure Input (s : SvmState) (p d expected : Ptr) (a b : Raw) (k : Key) : Prop where
  producer : View s p a
  programData : View s d b
  approval : Address.Stored s expected k
  stack : Space s

variable (h : Input s p d expected a b k)
include h

theorem step :
    ProducerCode.verify p d expected s =
      match check a b k with
      | none => .ok () (result s d b)
      | some c => .err c (if c == 6014 then s else result s d b) := by
  have heads := ProducerMembers.step h.producer h.programData
  have format := ProducerFormat.step h.producer h.programData
  have matchDigest := approved h.stack h.programData h.approval
  unfold ProducerRule.check
  cases hw : identities a b
  · rw [hw] at heads
    simp only [ProducerCode.verify,Bind.bind,SolanaM.bind,heads,Bool.false_eq_true,ite_false,
      Bool.false_and]
    rfl
  · rw [hw,ite_eq_left rfl] at heads
    rw [ProducerCode.verify,MakerClock.bind heads]
    cases hl : linked a b
    · rw [hl] at format
      simp only [Bind.bind,SolanaM.bind,format,Bool.false_eq_true,ite_false,Bool.true_and]
      rfl
    · rw [hl,ite_eq_left rfl] at format
      rw [MakerClock.bind format,matchDigest]
      cases (Sha256.hash b.data == Governance.asBytes k) <;> rfl

theorem accepted :
    ProducerCode.verify p d expected s = .ok () t ↔
      check a b k = none ∧ t = result s d b := by
  rw [step h]
  cases ProducerRule.check a b k <;> simp only [SvmStep.ok.injEq,true_and,false_and,reduceCtorEq]
  exact eq_comm

theorem refused :
    ProducerCode.verify p d expected s = .err code t ↔
      check a b k = some code ∧ t = (if code == 6014 then s else result s d b) := by
  rw [step h]
  cases ProducerRule.check a b k <;> simp only [SvmStep.err.injEq,Option.some.injEq,false_and,reduceCtorEq]
  grind

theorem successFrame (ok : ProducerCode.verify p d expected s = .ok () t) :
    Frame s t 48 := by
  rw [((accepted h).mp ok).2]
  exact (response h.stack h.programData).2.2

theorem failureFrame (err : ProducerCode.verify p d expected s = .err code t) :
    (t = s ∧ code = 6014) ∨ (Frame s t 48 ∧ code = 6015) := by
  obtain ⟨failed,rfl⟩ := (refused h).mp err
  have kinds : code = 6014 ∨ code = 6015 := by
    unfold ProducerRule.check at failed
    split at failed
    · split at failed <;> simp_all
    · simp_all
  rcases kinds with rfl|rfl
  · exact .inl ⟨rfl,rfl⟩
  · exact .inr ⟨(response h.stack h.programData).2.2,rfl⟩

end Program.ProducerVerified
