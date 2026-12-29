import BankRegLate

namespace Program.BankRegSigned
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankRegWire BankRegExtra BankRegTerms BankRegRule BankTable BankAuthority
open BankRegRoute BankWire BankObserved
variable {xs : List SerializedAccSpec} {e : Env} {hash : Registry.Digest}
open BankRegTree BankRegAuth GovernInput BankSetupSpace BankSetupRegion RegisterTree
variable {kind : Kind} {n : Ptr} {used : Nat} {b : UInt8} {w : SvmState}
open BankRegScratch BankRegRead
variable {keys : Nat → Key}
open BankRegBank BankSetupLedger
open CreateBank BankSetupMap
variable {post : SvmState} {i : Nat} {bs par : Bytes} {events : List Bytes}
open BankRegTrial
variable {code : Ptr} {x : Slots} {plan : Plan} {o d y : Raw} {seeds : List Bytes}
open BankRegLate BankRegDecision BankRegOutput BankRegMark

theorem extraCases (x : Slots) (kind : Kind) (n : Ptr) (w : SvmState) :
    excess x kind n w = .err 2040 w ∨ excess x kind n w = .err 6000 w := by
  cases kind
  · exact BankRegPrefix.scan x.sys 2 (n-4) false w
  all_goals exact BankRegPrefix.scan x.sys 2 (n-4) true w

def Refusal (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (kind : Kind) (e : Env) (code : Ptr) :=
  let x := slots p xs len
  let width := BankRegWire.width (selector kind)
  (xs.length < 4 ∧ code = Err.notEnoughAccountKeys ∧ post = s) ∨
  (4 ≤ xs.length ∧ len.toNat < width ∧ code = Err.invalidInstructionData ∧ post = s) ∨
  (4 ≤ xs.length ∧ width ≤ len.toNat ∧
    (trial x kind s = .err code post ∨
      ∃ b, trial x kind s = .ok b post ∧
        ((4 < xs.length ∧ (code = 2040 ∨ code = 6000)) ∨
        (xs.length = 4 ∧ code = 6021 ∧ ¬ Valid s p xs len kind ∧
          ∃ v, Paid s v p xs len kind e))))

def Receipt (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (kind : Kind) (e : Env) (keys : Nat → Key) (hash : Registry.Digest) (res : SvmStep Unit) :=
  match res with
  | .ok () post => Request s p xs len kind e keys hash ∧
      Effects s post p xs len (selector kind) e hash ∧ Output s post p xs len kind e hash
  | .err code post => ¬ Request s p xs len kind e keys hash ∧
      Refusal s post p xs len kind e code ∧ OwnerReceipt.visible s res = s

variable (h : Runtime s p xs len e keys kind)
include h

theorem failed (hash : Registry.Digest) (err : RegisterWire.entry p s = .err code post) :
    Refusal s post p xs len kind e code := by
  have count : BankRegWire.count (selector kind) = 4 := by cases kind <;> rfl
  have wire := h.input.wire
  have tag := h.input.tag
  by_cases many : 4 ≤ xs.length
  · by_cases wide : BankRegWire.width (selector kind) ≤ len.toNat
    · refine .inr (.inr ⟨many,wide,?_⟩)
      rw [stages wire tag many wide] at err
      cases step : trial (slots p xs len) kind s with
      | err c v =>
        simp only [Bind.bind,SolanaM.bind,step] at err
        cases err
        exact .inl rfl
      | ok b w =>
        simp only [Bind.bind,SolanaM.bind,step] at err
        by_cases eq : xs.length = 4
        · rw [ite_eq_left eq] at err
          obtain ⟨rfl,rfl,no,paid⟩ := invalid h hash ⟨eq.trans count.symm,wide⟩ step err
          exact .inr ⟨b,rfl,.inr ⟨eq,rfl,no,paid⟩⟩
        · rw [ite_eq_right eq] at err
          rcases extraCases (slots p xs len) kind (UInt64.ofNat xs.length) w with hit|hit
          all_goals
            rw [hit] at err
            cases err
            exact .inr ⟨b,rfl,.inl ⟨by omega,by decide⟩⟩
    · rw [BankRegWire.decode wire tag,count,ite_eq_left many,ite_eq_right wide] at err
      cases err
      exact .inr (.inl ⟨many,by omega,rfl,rfl⟩)
  · rw [BankRegWire.decode wire tag,count,ite_eq_right many] at err
    cases err
    exact .inl ⟨by omega,rfl,rfl⟩

theorem complete (hash : Registry.Digest) :
    Receipt s p xs len kind e keys hash (RegisterWire.entry p s) := by
  cases res : RegisterWire.entry p s with
  | ok r post =>
    cases r
    have req := (decision h hash).mp ⟨post,res⟩
    refine ⟨req,BankRegDecision.effects h hash res,?_⟩
    cases kind
    · exact rootResult h req.1 rfl hash res
    · exact childResult h req.1 rfl hash res
    · exact pageResult h req.1 rfl hash res
  | err c post =>
    exact ⟨(BankRegDecision.refused h hash).mpr ⟨c,post,res,by rw [res];rfl⟩,failed h hash res,rfl⟩

end Program.BankRegSigned
