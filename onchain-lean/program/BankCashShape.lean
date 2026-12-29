import BankCashToken

namespace Program.BankCashShape
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankCashWire
variable {n cursor : Ptr}

structure Shape (xs : List SerializedAccSpec) (pid : Pubkey) : Prop where
  owner : (descriptor xs 0).isDup = false
  domain : Field xs 1 82 pid
  margin : Field xs 2 1698 pid
  ledger : Field xs 3 76 pid
  token : BankCashToken.Fields xs

theorem original {pid : Pubkey} (sh : Shape xs pid) (hi : i < 9) :
    (descriptor xs i).isDup = false := by
  have rank : i = 0 ∨ i = 1 ∨ i = 2 ∨ i = 3 ∨ i = 4 ∨ i = 5 ∨ i = 6 ∨ i = 7 ∨ i = 8 := by omega
  rcases rank with rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl
  · exact sh.owner
  · exact sh.domain.original
  · exact sh.margin.original
  · exact sh.ledger.original
  · exact sh.token.mint.orig
  · exact sh.token.signer
  · exact sh.token.vault.orig
  · exact sh.token.wallet.orig
  · exact sh.token.program

theorem checked (h : BankObserved.Input s p xs len) (room : 296 ≤ s.stackSp.toNat)
    (cnt : 9 ≤ xs.length) (ok : inspect (layout p xs len) s = .ok () t) :
    Shape xs (receiver s p xs len) := by
  simp only [inspect,signer,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,requireSigner_ok_iff,
    bindDomain,requireKeyEq_ok_iff] at ok
  obtain ⟨_,⟨_,⟨mark,rfl⟩,_,rfl⟩,_,d,_,m,_,⟨_,rfl⟩,_,l,_,prog,_,token,key⟩ := ok
  obtain ⟨dh,df⟩ := BankObservationInputs.domain (by omega) d
  obtain ⟨mh,mf⟩ := BankCashCheck.margin (by have := df.level;omega) m
  have prior := compose df mf
  obtain ⟨lh,lf⟩ := BankCashCheck.ledger (by have := prior.level;omega) l
  exact ⟨BankShape.original (BankDescriptor.valid h (by omega)) mark,
    BankDescriptor.passed h (by omega) (initial _) dh,BankDescriptor.passed h (by omega) df mh,
    BankDescriptor.passed h (by omega) prior lh,
    BankCashToken.checked h cnt (compose prior lf) prog token key⟩

theorem passed (h : BankObserved.Input s p xs len) (tag : Selector s p xs len w)
    (ok : CashSigned.entry p s = .ok () post) :
    Fits xs ∧ 16 ≤ len.toNat ∧ ∃ t, inspect (layout p xs len) s = .ok () t := by
  have cnt : Fits xs := by
    obtain ⟨a,b⟩ := limits h.wire
    by_cases few : xs.length < 9
    · rw [a few] at ok;contradiction
    by_cases many : 255 < xs.length
    · rw [b many] at ok;contradiction
    exact ⟨by omega,by omega⟩
  rw [route h tag cnt,body,bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨t,pre,rest⟩ := ok
  rw [bind_ok_iff,OwnerContext.one] at rest
  obtain ⟨_,yes,_⟩ := rest
  have wide := (require_ok_iff ..).mp yes
  exact ⟨cnt,UInt64.le_iff_toNat_le.mp (of_decide_eq_true wide.1),t,pre⟩

theorem nine (h : BankObserved.Input s p xs len) (tag : Selector s p xs len false)
    (ok : CashSigned.entry p s = .ok () post) : xs.length = 9 := by
  have cnt := (passed h tag ok).1
  simp only [route h tag cnt,body,BankCashScan.move (layout p xs len)] at ok
  simp only [CashWitness.choose,Bool.false_eq_true,ite_false,bind_ok_iff,OwnerContext.one,
    require_ok_iff,beq_iff_eq] at ok
  obtain ⟨_,_,_,_,_,_,_,_,_,_,_,⟨num,_⟩,_⟩ := ok
  have eq := congrArg UInt64.toNat num
  rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt h.wire.lenLt64] at eq
  exact eq

end Program.BankCashShape
