import BankLookup

namespace Program.BankParents
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire GovernRoute
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n : Nat}

open GovernInput BankTable
variable {u v : SvmState} {q pid width tag code : Ptr} {used : Nat} {e : Governance.Env}
open BankObserved
open OwnerScratch OwnerEvents GovernLookup

structure Parents (xs : List SerializedAccSpec) (program : Pubkey) : Prop where
  first : (descriptor xs 0).isDup = false
  signed : (descriptor xs 0).isSigner ≠ 0
  config : Field xs 1 42 program
  domain : Field xs 2 82 program

variable (h : BankObserved.Input s p xs len)
include h

theorem signer (idx : 0 < xs.length) (mark : s.mem (accPtr p xs 0) = ABI.nonDupMarker)
    (sig : s.readU8 (accPtr p xs 0+ABI.accIsSignerOffset) ≠ 0) :
    (descriptor xs 0).isDup = false ∧ (descriptor xs 0).isSigner ≠ 0 := by
  have valid := BankDescriptor.valid h idx
  have first := BankShape.original valid mark
  rw [ValidAccSlot,ite_eq_right (by simp [first])] at valid
  exact ⟨first,fun no => sig (valid.2.1.trans no)⟩

theorem authority (many : 3 ≤ xs.length) (ok : root p xs len s = .ok () t) :
    Parents xs (receiver s p xs len) ∧ Frame s t 160 := by
  rw [root,GovernRoot.parts] at ok
  simp only [bind_ok_iff,OwnerContext.one,GovernRoot.start,GovernRoot.next,
    requireNonDup_ok_iff,requireSigner_ok_iff,requireKeyEq_ok_iff] at ok
  obtain ⟨v,⟨_,⟨marker,rfl⟩,_,⟨sig,rfl⟩,cfg⟩,u,look,w,⟨_,⟨_,rfl⟩,dom⟩,last⟩ := ok
  obtain ⟨check,rfl⟩ := BankObserved.header cfg
  obtain ⟨checkD,rfl⟩ := BankObserved.header dom
  have space := h.room
  have f := BankScratch.protocol (by omega) look
  have g := BankLookup.domain (by have := f.level;omega) last
  obtain ⟨first,signed⟩ := signer h (by omega) marker sig
  exact ⟨⟨first,signed,BankDescriptor.passed h (by omega) (initial _) check,
    BankDescriptor.passed h (by omega) f checkD⟩,compose f g⟩

end Program.BankParents
