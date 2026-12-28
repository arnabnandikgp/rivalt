import BankParents

namespace Program.BankBody
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire GovernRoute
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n : Nat}

open GovernInput BankTable
variable {u v : SvmState} {q pid width tag code : Ptr} {used : Nat} {e : Governance.Env}
open BankObserved
open OwnerScratch OwnerEvents GovernLookup
open BankParents

structure Markets (xs : List SerializedAccSpec) (program : Pubkey) : Prop where
  market : Field xs 3 83 program
  state : Field xs 4 51 program

def Body (xs : List SerializedAccSpec) (program : Pubkey) :=
  Parents xs program ∧
    ((xs.length = 4 ∧ Field xs 3 88 program) ∨
      (Markets xs program ∧ (xs.length = 5 ∨ (xs.length = 6 ∧ Field xs 5 243 program))))

variable (h : BankObserved.Input s p xs len)
include h

theorem market (many : 5 ≤ xs.length) (f : Frame s t 160)
    (ok : terms p xs len t = .ok () u) :
    Markets xs (receiver s p xs len) ∧ Frame s u 248 := by
  rw [terms,GovernMarket.parts,bind_ok_iff] at ok
  obtain ⟨⟨⟩,_,first,rest⟩ := ok
  obtain ⟨m,rfl⟩ := BankObserved.owned first
  rw [GovernMarket.tailStep] at rest
  simp only [bind_ok_iff,OwnerContext.one] at rest
  obtain ⟨v,look,_,second,last⟩ := rest
  obtain ⟨st,rfl⟩ := BankObserved.owned second
  have g := BankLookup.market (by have := f.level;have := h.room;omega) look
  exact ⟨⟨BankDescriptor.passed h (by omega) f m,
    BankDescriptor.passed h (by omega) (compose f g) st⟩,
    compose f (BankLookup.state g last)⟩

theorem five (count : xs.length = 5) (ok : Govern.entry p s = .ok () t) :
    Body xs (receiver s p xs len) := by
  rw [marketEntry h.wire count,GovernRoute.five,bind_ok_iff] at ok
  obtain ⟨⟨⟩,u,auth,next⟩ := ok
  obtain ⟨⟨⟩,v,terms,_⟩ := (bind_ok_iff ..).mp next
  obtain ⟨root,f⟩ := authority h (by omega) auth
  exact ⟨root,.inr ⟨(market h (by omega) f terms).1,.inl count⟩⟩

end Program.BankBody
