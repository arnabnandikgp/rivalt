import BankFundErrors

namespace Program.BankFundCodes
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
open ObserveTerms BankActivationResult
variable {sp ap msg fp : Ptr} {ix : Bytes} {st : Raw}
open BankFundErrors

theorem classification (h : BankFundService.Runtime s p xs len e keys)
    (sel : (BankWire.message s p xs len).take 8 = fundTag)
    (body : Body xs (receiver s p xs len)) (form : Form (args s p xs len) num)
    (admin : ObserveAccess.Authorized e (row s p xs 0) (row s p xs 1) (row s p xs 2)
      (row s p xs 3) (row s p xs 4))
    (first : BankCreateAttempt.Addressed e (row s p xs 0) (row s p xs 6) (row s p xs 8)
      (ObserveFundRecord.seeds (row s p xs 3) false))
    (second : BankCreateAttempt.Addressed e (row s p xs 0) (row s p xs 7) (row s p xs 8)
      (ObserveFundRecord.seeds (row s p xs 3) true))
    (paid : costBoth s ≤ (descriptor xs 0).lamports.toNat)
    (riskOk : Governance.risk e (row s p xs 2) (row s p xs 3) (row s p xs 5) ∧
      (row s p xs 5).account.writable = true) :
    outcome (ObserveSetup.entry p s) =
      expected e (row s p xs 4) (row s p xs 5) (args s p xs len) num := by
  have link := BankFundLinked.link body h sel form
  obtain ⟨t,yes⟩ := (ObserveAccess.authorized link.admin 6007).iff.mpr admin
  have tab := (context body h).table
  have cash : funds s (slots p xs len).g = (descriptor xs 0).lamports.toNat :=
    congrArg UInt64.toNat (slot tab (i := 0) (by have := body.count;omega)).balance
  obtain ⟨v,one⟩ := (BankFundingPrefix.first link yes).mpr
    ⟨first,by rw [cash];exact Nat.le_trans (Nat.le_add_right _ _) paid⟩
  obtain ⟨u,two⟩ := (BankFundingPrefix.second link yes one).mpr ⟨second,by rw [cash];exact paid⟩
  have calls : Both t u (slots p xs len) := ⟨v,one,two⟩
  obtain ⟨_,_,alloc⟩ := ObserveFundBank.paid (link.bank t yes) calls
  have view := link.risk t u yes calls
  have rule := ObserveAccess.snapshot view
  obtain ⟨w,check⟩ := rule.iff.mpr riskOk
  change ObserveFundRoute.risk (slots p xs len) u = .ok () w at check
  have fr := rule.frame w check
  have read := link.inputs t u yes calls
  rw [BankFundingStop.both link yes calls]
  simp only [Bind.bind,SolanaM.bind,check]
  by_cases good : eligible e (row s p xs 4) (row s p xs 5) (args s p xs len) num
  · obtain ⟨_,last,_⟩ := (ObserveFundFinish.complete read fr view.account view.len alloc.terms alloc.state).2 good
    rw [last,BankFundErrors.accepted good]
    rfl
  · obtain ⟨c,v,eq,err⟩ := rejected (ObserveFundFinish.inputs read fr view.account view.len) good
    rw [eq,ObserveFundFinish.issue,ObserveFundWrite.parts]
    simp only [Bind.bind,SolanaM.bind,err,outcome]

end Program.BankFundCodes
