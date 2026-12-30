import BankFundResult

namespace Program.BankFundSigned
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
open BankFundResult

structure Result (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (oracle : Key) (lookup : Derive) : Prop where
  affordable : costBoth s ≤ (descriptor xs 0).lamports.toNat
  payer : funds post (accPtr p xs 0) = (descriptor xs 0).lamports.toNat - costBoth s
  terms : funds post (accPtr p xs 6) = cost s 283
  accumulator : funds post (accPtr p xs 7) = cost s 150
  conserved : funds post (accPtr p xs 0) + funds post (accPtr p xs 6) + funds post (accPtr p xs 7) =
    (descriptor xs 0).lamports.toNat
  future : e.clock.time.toNat < ObserveTerms.deadline e (args s p xs len)
  written : ∃ num, Written s post p xs len num e oracle lookup

def Receipt (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) (oracle : Key) (lookup : Derive) (step : SvmStep Unit) :=
  match step with
  | .ok () post => Request s p xs len e keys ∧ Result s post p xs len e oracle lookup
  | .err _ _ => ¬ Request s p xs len e keys ∧ OwnerReceipt.visible s step = s

include h sel

theorem committed (ok : ObserveSetup.entry p s = .ok () t) (oracle : Key) (lookup : Derive) :
    Result s t p xs len e oracle lookup := by
  obtain ⟨body,num,form⟩ := required h.serialized sel (by have := h.room;omega) h.calls ok
  have tab := (context body h).table
  have cnt := body.count
  have cash : funds s (slots p xs len).g = (descriptor xs 0).lamports.toNat :=
    congrArg UInt64.toNat (slot tab (i := 0) (by omega)).balance
  have link := BankFundLinked.link body h sel form
  obtain ⟨paid,debit,left,right,total,_,future,_⟩ := ObserveFundEntry.committed link oracle lookup ok
  rw [cash] at paid debit total
  exact ⟨paid,debit,left,right,total,future,num,written h sel body form ok oracle lookup⟩

theorem complete (oracle : Key) (lookup : Derive) :
    Receipt s p xs len e keys oracle lookup (ObserveSetup.entry p s) := by
  cases step : ObserveSetup.entry p s with
  | ok r post =>
    cases r
    exact ⟨(decision h sel).mp ⟨post,step⟩,committed h sel step oracle lookup⟩
  | err c scratch =>
    exact ⟨(refused h sel).mpr ⟨c,scratch,step,by rw [step];rfl⟩,rfl⟩

end Program.BankFundSigned
