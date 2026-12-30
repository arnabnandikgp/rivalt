import BankRiskSettlement

namespace Program.BankRiskFinal
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankTable BankAuthority BankObserved Governance GovernInput GovernCheck
variable {xs : List SerializedAccSpec} {e : Env} {i j n used : Nat} {code : Ptr}
open BankWire BankSetupWire BankSetupTable ObserveRiskRoute BankSetupRisk
open CreateBank BankRiskBank
variable {keys : Nat → Key} {oracle : Key} {lookup : Derive}
open BankRiskDecision BankRiskResult
open BankSetupLedger
variable (h : BankRiskBank.Runtime s p xs len e keys)
    (tag : (message s p xs len).take 8 = riskTag)
    (price : CreateRent.Supported s.rent 243)

abbrev pre (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  [row s p xs 0,row s p xs 1,row s p xs 2,row s p xs 3,row s p xs 4,row s p xs 5,row s p xs 6]

abbrev balances (xs : List SerializedAccSpec) :=
  [cash xs 0,cash xs 1,cash xs 2,cash xs 3,cash xs 4,cash xs 5,cash xs 6]

abbrev step (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (e : Env) :=
  charge (CreateRent.schedule s.rent) e (row s p xs 0) (row s p xs 5) 243

abbrev report (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  BankRiskSettlement.report (row s p xs 0) (row s p xs 1) (row s p xs 2) (row s p xs 3)
    (row s p xs 4) (BankRiskResult.image s t p xs) (row s p xs 6)

def Projected (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (e : Env) :=
  let call := (step s p xs e).call
  let r := CreateRent.schedule s.rent
  let payment := cost s 243
  let paid := [funds t (accPtr p xs 0),cash xs 1,cash xs 2,cash xs 3,cash xs 4,
    funds t (accPtr p xs 5),cash xs 6]
  Rent.steps r e.runtime BankRiskSettlement.op (pre s p xs) (balances xs) = some [step s p xs e] ∧
  Rent.finalize r e.runtime (pre s p xs) (balances xs) [step s p xs e] (report s t p xs) =
    some (if Residual r (cash xs 0) payment then ⟨report s t p xs,paid,[call],[call]⟩
      else ⟨Engine.stop (pre s p xs),balances xs,[],[call]⟩)

include h tag price

theorem target (ok : ObserveSetup.entry p s = .ok () t) :
    Target (CreateRent.schedule s.rent) (row s p xs 0) (row s p xs 5) (row s p xs 6) 243 := by
  obtain ⟨shape,ready⟩ := required h.serialized tag (by have := h.room;omega) ok
  have uniq := BankSetupRisk.unique shape
  have cnt := shape.count
  have vals := priced price
  refine ⟨ready,?_,vals.1,vals.2⟩
  rw [BankAlias.named h.canonical uniq (i := 5) (by omega),
    BankAlias.named h.canonical uniq (i := 0) (by omega)]
  exact Ne.symm ((BankAlias.distinct h.canonical).mp uniq 5 (by omega) 0 (by decide))

theorem settled (ok : ObserveSetup.entry p s = .ok () t)
    (profile : Profile (CreateRent.schedule s.rent) e (row s p xs 0) (cash xs 0)) :
    Projected s t p xs e := by
  have entry := target h tag price ok
  have shape := layout h ((decision h tag).mp ⟨_,ok⟩)
  have zero : cash xs 5 = 0 := by rw [cash,shape.empty];rfl
  obtain ⟨paid,debit,credit,_,_,_,_,_,_,_,b,_,out⟩ := BankRiskSigned.committed h tag ok 0 e.derive
  have lenOut : (BankRiskResult.image s t p xs).data.length = 243 := by
    simp only [BankRiskResult.image,BankWire.length]
  have key : (BankRiskResult.image s t p xs).account.key = (row s p xs 5).account.key := rfl
  have prog : (BankRiskResult.image s t p xs).account.program = e.runtime.clearing := by rw [out];rfl
  unfold Projected
  dsimp only
  rw [balances,zero,debit,credit]
  exact ⟨BankRiskSettlement.plan profile entry (row s p xs 1) (row s p xs 2) (row s p xs 3)
    (row s p xs 4) (descriptor xs 1).lamports (descriptor xs 2).lamports (descriptor xs 3).lamports
    (descriptor xs 4).lamports (descriptor xs 6).lamports,
    BankRiskSettlement.final profile entry (row s p xs 1) (row s p xs 2) (row s p xs 3)
    (row s p xs 4) (descriptor xs 1).lamports (descriptor xs 2).lamports (descriptor xs 3).lamports
    (descriptor xs 4).lamports (descriptor xs 6).lamports (out := BankRiskResult.image s t p xs)
      lenOut key prog paid⟩

end Program.BankRiskFinal
