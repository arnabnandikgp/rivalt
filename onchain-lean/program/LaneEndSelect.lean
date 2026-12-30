import LaneEndCashLookup

namespace Program.LaneEndSelect
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open CashAccounts
open LaneEndWitness (Extra residualSeeds domainSeeds ledgerSeeds)
open LaneEndCredit (carry unit)
variable {e : FirmRule.Env} {find : List Bytes → Option Key} {xs : List Raw}
  {row cash domain : Raw} {id lid : Key} {x : Extra}

theorem identity (hit : RiskWire.lookup xs id = some row) : row.account.key = id := by
  unfold RiskWire.lookup at hit
  have name := List.find?_some hit
  exact beq_iff_eq.mp name

theorem different {a b : Key} {u v : Raw} (first : RiskWire.lookup xs a = some u)
    (second : RiskWire.lookup xs b = some v) (unequal : u.data.length ≠ v.data.length) : a ≠ b := by
  intro same
  rw [same,second] at first
  cases first
  contradiction

def ownerOnly (row : Raw) : Extra :=
  {LaneEndWitness.empty with prior := Wire.read row.data 76 16, sequence := Wire.read row.data 92 8, residual := some row.account.key}

def funded (row cash : Raw) : Extra :=
  {ownerOnly row with ledger := LaneEndLedger.ledger cash, cash := some cash.account.key}

def select (e : FirmRule.Env) (find : List Bytes → Option Key) (ma pos : Raw)
    (xs : List Raw) : Option Extra := do
  let f := Wire.read pos.data 149 8
  if f = 0 then
    guard xs.isEmpty
    return LaneEndWitness.empty
  let row ← LaneEndLookup.request e find ma xs
  let prior := Wire.read row.data 76 16
  guard (prior < unit)
  if carry prior f = 0 then
    guard (xs.length == 1)
    return ownerOnly row
  let cash ← LaneEndLedgerView.request e find ma xs
  guard (xs.length == 3)
  return funded row cash

theorem disjoint (a : RiskWire.lookup xs id = some row)
    (b : RiskWire.lookup xs (key ma 10) = some domain)
    (c : RiskWire.lookup xs lid = some cash) (owner : LaneEndOwnerRow.valid e ma row = true)
    (info : FirmWriteRule.record e domain 82 domainTag = true)
    (ledger : LaneEndCashRow.valid e ma cash = true) :
    id ≠ domain.account.key ∧ lid ≠ id ∧ lid ≠ domain.account.key := by
  rw [identity b]
  simp only [LaneEndOwnerRow.valid,LaneEndCashRow.valid,FirmWriteRule.record,Bool.and_eq_true,
    beq_iff_eq] at owner info ledger
  refine ⟨different a b ?_,different c a ?_,different c b ?_⟩ <;> omega

theorem owner :
    LaneEndLookup.request e find ma xs = some row ↔
      ∃ id, find (residualSeeds ma) = some id ∧ RiskWire.lookup xs id = some row ∧
        LaneEndOwnerRow.valid e ma row = true := by
  simp [LaneEndLookup.request,guard,Option.bind_eq_some_iff]

theorem payment :
    LaneEndLedgerView.request e find ma xs = some cash ↔
      ∃ d, RiskWire.lookup xs (key ma 10) = some d ∧
        (!d.executable && FirmWriteRule.record e d 82 domainTag && byte d 8 == 7 &&
          find (domainSeeds d) == some d.account.key) = true ∧
        ∃ lid, find (ledgerSeeds d) = some lid ∧
          RiskWire.lookup xs lid = some cash ∧ LaneEndCashRow.valid e ma cash = true := by
  simp [LaneEndLedgerView.request,LaneEndLedgerView.cfg,LaneEndLedgerView.cash,
    LaneEndDomain.request,guard,Option.bind_eq_some_iff]
  grind

theorem guarded {α : Type} {a : α} {p : Prop} [Decidable p] {k : Unit → Option α} :
    ((guard p : Option Unit).bind k = some a) ↔ p ∧ k () = some a := by
  by_cases h : p
  · simp [guard,h]
  · rw [guard,ite_eq_right h]
    change (none : Option α) = some a ↔ _
    simp [h]

theorem comparison (e : FirmRule.Env) (find : List Bytes → Option Key) (ma pos : Raw) (xs : List Raw) :
    select e find ma pos xs = LaneEndWitness.read e find ma pos xs := by
  unfold select LaneEndWitness.read
  by_cases zero : Wire.read pos.data 149 8 = 0
  · rw [ite_eq_left zero,ite_eq_left zero]
  rw [ite_eq_right zero,ite_eq_right zero]
  apply Option.ext
  intro out
  simp only [Option.bind_eq_bind]
  rw [Option.bind_eq_some_iff,Option.bind_eq_some_iff]
  constructor
  · rintro ⟨row,req,after⟩
    obtain ⟨id,addr,hit,allowed⟩ := owner.mp req
    refine ⟨id,addr,(Option.bind_eq_some_iff).mpr ⟨row,hit,guarded.mpr ⟨allowed,?_⟩⟩⟩
    rw [guarded] at after ⊢
    refine ⟨after.1,?_⟩
    have step := after.2
    split at step <;> rename_i paid
    · rw [ite_eq_left paid,← identity hit]
      exact step
    · rw [ite_eq_right paid]
      obtain ⟨cash,request,ret⟩ := Option.bind_eq_some_iff.mp step
      obtain ⟨d,dom,info,lid,name,record,ok⟩ := payment.mp request
      refine Option.bind_eq_some_iff.mpr ⟨d,dom,guarded.mpr ⟨info,Option.bind_eq_some_iff.mpr
        ⟨lid,name,Option.bind_eq_some_iff.mpr ⟨cash,record,guarded.mpr ?_⟩⟩⟩⟩
      have distinct := disjoint hit dom record allowed
        (Bool.and_eq_true_iff.mp (Bool.and_eq_true_iff.mp (Bool.and_eq_true_iff.mp info).1).1).2 ok
      rw [guarded] at ret
      refine ⟨?_,?_⟩
      · exact Bool.and_eq_true_iff.mpr ⟨Bool.and_eq_true_iff.mpr ⟨Bool.and_eq_true_iff.mpr
          ⟨Bool.and_eq_true_iff.mpr ⟨ok,ret.1⟩,bne_iff_ne.mpr distinct.1⟩,
          bne_iff_ne.mpr distinct.2.1⟩,bne_iff_ne.mpr distinct.2.2⟩
      · rw [← identity hit,← identity record]
        exact ret.2
  · rintro ⟨id,addr,after⟩
    obtain ⟨row,hit,yes⟩ := Option.bind_eq_some_iff.mp after
    obtain ⟨allowed,next⟩ := guarded.mp yes
    refine ⟨row,owner.mpr ⟨id,addr,hit,allowed⟩,?_⟩
    rw [guarded] at next ⊢
    refine ⟨next.1,?_⟩
    have step := next.2
    split at step <;> rename_i paid
    · rw [ite_eq_left paid]
      rw [← identity hit] at step
      exact step
    · rw [ite_eq_right paid]
      obtain ⟨d,dom,yes⟩ := Option.bind_eq_some_iff.mp step
      obtain ⟨info,a⟩ := guarded.mp yes
      obtain ⟨lid,name,b⟩ := Option.bind_eq_some_iff.mp a
      obtain ⟨cash,record,c⟩ := Option.bind_eq_some_iff.mp b
      obtain ⟨ok,ret⟩ := guarded.mp c
      have pair := Bool.and_eq_true_iff.mp (Bool.and_eq_true_iff.mp
        (Bool.and_eq_true_iff.mp (Bool.and_eq_true_iff.mp ok).1).1).1
      refine Option.bind_eq_some_iff.mpr ⟨cash,payment.mpr ⟨d,dom,info,lid,name,record,pair.1⟩,
        guarded.mpr ⟨pair.2,?_⟩⟩
      rw [← identity hit,← identity record] at ret
      exact ret

end Program.LaneEndSelect
