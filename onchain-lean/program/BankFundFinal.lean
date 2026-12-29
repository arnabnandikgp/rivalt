import BankFundSettlement

namespace Program.BankFundFinal
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankTable BankAuthority BankObserved Governance GovernInput GovernCheck
variable {xs : List SerializedAccSpec} {e : Env} {i j n used : Nat} {code : Ptr}
open BankWire BankSetupWire BankSetupTable BankSetupMap ObserveFundBank
variable {v w z : SvmState} {acc : Bool} {b : UInt8} {k q d m g pid : Ptr} {keys : Nat → Key}
open BankFundScope BankFundRequired
variable {num : Ptr} {bs : Bytes} {a : Raw}
open ObserveFundRoute BankSetupSpace

open BankFundService
open BankFundLinked ObserveFundHost
variable {oracle : Key} {lookup : Derive}
open CreateBank BankFundDecision
variable {post : SvmState} {x y r : Raw} {ys zs : Bytes}
open BankFundFrame BankFundHeader

variable (h : BankFundService.Runtime s p xs len e keys)
    (sel : (BankWire.message s p xs len).take 8 = fundTag)
open BankSetupLedger BankFundResult
variable (firstPrice : CreateRent.Supported s.rent 283) (secondPrice : CreateRent.Supported s.rent 150)

abbrev balances (xs : List SerializedAccSpec) :=
  [cash xs 0,cash xs 1,cash xs 2,cash xs 3,cash xs 4,cash xs 5,cash xs 6,cash xs 7,cash xs 8]

abbrev steps (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (e : Env) :=
  [charge (CreateRent.schedule s.rent) e (row s p xs 0) (row s p xs 6) 283,
   charge (CreateRent.schedule s.rent) e (row s p xs 0) (row s p xs 7) 150]

def Projected (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (e : Env) :=
  let plan := steps s p xs e
  let calls := plan.map Rent.Step.call
  let r := CreateRent.schedule s.rent
  let done : Engine.Report := ⟨true,output s t p xs,[],none⟩
  let paid := [funds t (accPtr p xs 0),cash xs 1,cash xs 2,cash xs 3,cash xs 4,cash xs 5,
    funds t (accPtr p xs 6),funds t (accPtr p xs 7),cash xs 8]
  Rent.steps r e.runtime BankFundSettlement.op (pre s p xs) (balances xs) = some plan ∧
  Rent.finalize r e.runtime (pre s p xs) (balances xs) plan done =
    some (if Residual r (cash xs 0) (costBoth s) then ⟨done,paid,calls,calls⟩
      else ⟨Engine.stop (pre s p xs),balances xs,[],calls⟩)

include h sel firstPrice secondPrice

theorem targets (ok : ObserveSetup.entry p s = .ok () t) :
    Target (CreateRent.schedule s.rent) (row s p xs 0) (row s p xs 6) (row s p xs 8) 283 ∧
    Target (CreateRent.schedule s.rent) (row s p xs 0) (row s p xs 7) (row s p xs 8) 150 := by
  have req := (decision h sel).mp ⟨_,ok⟩
  have body := layout h req
  have uniq := original body
  have cnt := body.count
  obtain ⟨_,_,_,_,_,_,_,_,_,_,_,rf,_,ra,_⟩ := req
  have ne (j : Nat) (idx : j < xs.length) (nz : 0 < j) :
      (row s p xs j).account.key ≠ (row s p xs 0).account.key := by
    rw [BankAlias.named h.canonical uniq idx,BankAlias.named h.canonical uniq (i := 0) (by omega)]
    exact Ne.symm ((BankAlias.distinct h.canonical).mp uniq j idx 0 nz)
  exact ⟨⟨rf,ne 6 (by omega) (by decide),(priced firstPrice).1,(priced firstPrice).2⟩,
    ⟨ra,ne 7 (by omega) (by decide),(priced secondPrice).1,(priced secondPrice).2⟩⟩

theorem settled (ok : ObserveSetup.entry p s = .ok () t)
    (profile : Profile (CreateRent.schedule s.rent) e (row s p xs 0) (cash xs 0)) :
    Projected s t p xs e := by
  obtain ⟨left,right⟩ := targets h sel firstPrice secondPrice ok
  have body := layout h ((decision h sel).mp ⟨_,ok⟩)
  have zf : cash xs 6 = 0 := by rw [cash,body.first];rfl
  have za : cash xs 7 = 0 := by rw [cash,body.second];rfl
  have result := BankFundSigned.committed h sel ok 0 e.derive
  obtain ⟨_,w⟩ := result.written
  unfold Projected
  dsimp only
  rw [balances,zf,za,result.payer,result.terms,result.accumulator]
  exact ⟨BankFundSettlement.plan profile left right (row s p xs 1) (row s p xs 2) (row s p xs 3)
    (row s p xs 4) (row s p xs 5) (descriptor xs 1).lamports (descriptor xs 2).lamports
    (descriptor xs 3).lamports (descriptor xs 4).lamports (descriptor xs 5).lamports (descriptor xs 8).lamports,
    BankFundSettlement.final profile left right (row s p xs 1) (row s p xs 2) (row s p xs 3)
    (row s p xs 4) (descriptor xs 1).lamports (descriptor xs 2).lamports (descriptor xs 3).lamports
    (descriptor xs 4).lamports (descriptor xs 5).lamports (descriptor xs 8).lamports
    (riskOut := snapshot s t p xs) (a := row s p xs 5)
    (fundOut := createdRow s t p xs 6 283) (accOut := createdRow s t p xs 7 150)
    rfl w.initial.fundSize rfl w.first.owner w.initial.accSize rfl w.second.owner result.affordable⟩

end Program.BankFundFinal
